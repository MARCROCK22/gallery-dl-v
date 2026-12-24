// Copyright 2022-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.zerochan.net/
module zerochan

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?zerochan\.net'

// site is what the classes have in common.
const site = Class{
	category:         'zerochan'
	basecategory:     'booru'
	filename_fmt:     '{id}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://www.zerochan.net'
	cookies_domain:   '.zerochan.net'
	useragent:        util.useragent_gallerydl
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'ZerochanTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + r'/(?!\d+$)([^?#]+)/?(?:\?([^#]+))?'
		example:       'https://www.zerochan.net/TAG'
		new:           fn () Site {
			return &ZerochanTag{}
		}
	},
	Class{
		...site
		name:        'ZerochanImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/(\d+)'
		example:     'https://www.zerochan.net/12345'
		new:         fn () Site {
			return &ZerochanImage{}
		}
	},
]

const cookies_names = ['z_id', 'z_hash']

// Zerochan is the base of the zerochan extractors.
struct Zerochan {
	booru.BooruExtractor
mut:
	logged_in bool
}

fn (mut x Zerochan) init() ! {
	x.page_start = 1
	x.per_page = 200
}

fn (mut x Zerochan) login() ! {
	x.logged_in = true
	if x.cookies_check(cookies_names) {
		return
	}

	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('zerochan._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		}, exp: 90 * 86400, mem: false)!)
		return
	}

	x.logged_in = false
}

fn (mut x Zerochan) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	url := x.root + '/login'
	headers := {
		'Origin':  x.root
		'Referer': url
	}
	data := v({
		'ref':      '/'
		'name':     username
		'password': password
		'login':    'Login'
	})

	response := x.request(url, method: 'POST', headers: headers, data: data, expected: [500])!
	if response.history.len == 0 {
		return exception.authentication()
	}

	return extractor.cookie_jar(response.cookies)
}

fn (mut x Zerochan) parse_entry_html(entry_id Value) !Value {
	url := '${x.root}/${entry_id}'
	page := x.request(url, expected: [500])!.text()

	jsonld := x.extract_jsonld(page) or {
		return value.dict({
			'id': entry_id
		})
	}

	mut extr := text.extract_from(page)
	data := value.dict({
		'id':       v(text.parse_int(entry_id))
		'file_url': jsonld.at('contentUrl')!
		'date':     v(dt.parse_iso(jsonld.at('datePublished')!))
		'width':    v(text.parse_int(cut(jsonld.at('width')!, -3)!))
		'height':   v(text.parse_int(cut(jsonld.at('height')!, -3)!))
		'size':     v(text.parse_bytes(cut(jsonld.at('contentSize')!, -1)!))
	})
	data.set('path', text.split_html(extr.get('class="breadcrumbs', '</nav>'))#[2..])
	data.set('uploader', extr.get('href="/user/', '"'))
	html := extr.get('<ul id="tags"', '</ul>')
	mut tags := []string{}
	for tag in html.split('<li class=')[1..] {
		category := text.extr(tag, '"', '"')
		name := text.unescape(text.extr(tag, 'data-tag="', '"'))
		tags << text.capitalize(category.all_before(' ')) + ':' + name
	}
	data.set('tags', tags)
	_, _, source := text.rpartition(extr.get('id="source-url"', '</p>'), '</s>')
	data.set('source', text.unescape(text.remove_html(source)))
	data.set('author', jsonld.at('author', 'name') or { v('') })

	return data
}

// cut is x[:end] of a str.
fn cut(x Value, end int) !string {
	if !x.is_str() {
		return value.new_error('TypeError', "'${x.type_name()}' object is not subscriptable")
	}
	return value.slice(x.s, 0, end)
}

fn (mut x Zerochan) parse_entry_api(entry_id Value) !Value {
	url := '${x.root}/${entry_id}?json'
	txt := x.request(url, expected: [500])!.text()
	item := util.json_loads(txt) or {
		parsed := parse_json(txt)
		parsed.set('id', text.parse_int(entry_id))
		parsed
	}

	data := value.dict({
		'id':       item.at('id')!
		'file_url': item.at('full')!
		'width':    item.at('width')!
		'height':   item.at('height')!
		'size':     item.at('size')!
		'name':     item.at('primary')!
		'md5':      item.at('hash')!
		'source':   item.get('source')
	})

	if !x.logged_in {
		data.set('tags', item.at('tags')!)
	}

	return data
}

// parse_json reads the data of a response that is not valid JSON.
fn parse_json(txt_ string) Value {
	txt := re.re(r'[\x00-\x1f\x7f]').sub('', txt_)
	main_, _, tags_ := text.partition(txt, 'tags": [')

	item := value.new_dict()
	for line in main_.split(',  "')[1..] {
		key, _, val := text.partition(line, '": ')
		if key != '' {
			item.set(key, if val == '' {
				v(val)
			} else if val[0] == `"` {
				v(value.slice(val, 1, -1))
			} else {
				v(text.parse_int(val))
			})
		}
	}

	mut tags := value.slice(tags_, 5).split('",    "')
	tags[tags.len - 1] = value.slice(tags.last(), 0, -5)
	item.set('tags', tags)

	return item
}

fn (mut x Zerochan) tags(post Value, _ string) ! {
	mut tags := map[string][]string{}
	for tag in post.at('tags')!.iter()! {
		category, _, name := text.partition(tag.as_str('partition')!, ':')
		tags[category] << name
	}
	for key, val in tags {
		post.set('tags_' + text.lower(key), val)
	}
}

struct ZerochanTag {
	Zerochan
mut:
	html_pages bool // whether posts() is posts_html(), or else posts_api()
	exts       []string
}

fn (mut x ZerochanTag) init() ! {
	x.Zerochan.init()!
	if x.config('pagination') == v('html') {
		x.html_pages = true
		x.per_page = 24
	}

	exts := x.config('extensions')
	x.exts = if !exts.truthy() {
		['jpg', 'png', 'webp', 'gif']
	} else if exts.is_str() {
		exts.s.split(',')
	} else {
		exts.strings()
	}
}

fn (mut x ZerochanTag) items() ! {
	booru.items(mut x)!
}

fn (mut x ZerochanTag) metadata() !Value {
	return value.dict({
		'search_tags': v(text.unquote(x.group(0).replace('+', ' ')))
	})
}

fn (mut x ZerochanTag) posts(emit Emit) ! {
	if x.html_pages {
		x.posts_html(emit)!
	} else {
		x.posts_api(emit)!
	}
}

fn (mut x ZerochanTag) posts_html(emit Emit) ! {
	url := '${x.root}/${x.group(0)}'
	metadata := x.config('metadata').truthy()

	params := text.parse_query(x.group(1), true)
	mut pnum := text.parse_int(params.get('p'), x.page_start)
	params.set('p', pnum)

	for {
		response := x.request(url, params: params, expected: [500]) or {
			if status_of(err) == 404 {
				return
			}
			return err
		}
		page := response.text()
		thumbs := text.extr(page, '<ul id="thumbs', '</ul>')
		mut extr := text.extract_from(thumbs)

		for {
			if extr.get('<li class="', '>') == '' {
				break
			}

			if metadata {
				entry_id := v(extr.get('href="/', '"'))
				post := x.parse_entry_html(entry_id)!
				post.update(x.parse_entry_api(entry_id)!)
				emit(post)!
			} else {
				emit(value.dict({
					'id':       v(extr.get('href="/', '"'))
					'name':     v(extr.get('alt="', '"'))
					'width':    v(extr.get('title="', '&#10005;'))
					'height':   v(extr.get('', ' '))
					'size':     v(extr.get('', 'b'))
					'file_url': v('https://static.' + extr.get('<a href="https://static.', '"'))
				}))!
			}
		}

		if !page.contains('rel="next"') {
			break
		}
		pnum++
		params.set('p', pnum)
	}
}

fn (mut x ZerochanTag) posts_api(emit Emit) ! {
	mut url := '${x.root}/${x.group(0)}'
	metadata := x.config('metadata').truthy()

	params := text.parse_query(x.group(1), true)
	mut pnum := text.parse_int(params.get('p'), x.page_start)
	params.set('p', pnum)
	params.setdefault('l', x.per_page)
	params.set('json', '1')

	for {
		response := x.request(url, params: params, expected: [500], allow_redirects: false) or {
			if status_of(err) == 404 {
				return
			}
			return err
		}

		if response.status >= 300 && response.status < 400 {
			location := response.headers.get('location') or {
				return value.new_error('KeyError', "'location'")
			}
			url = text.urljoin(x.root, location)
			x.log.warning('HTTP redirect to ${url}')
			if x.config('redirects').truthy() {
				continue
			}
			return exception.abort()
		}

		data := response.json() or {
			// strip HTML inserts in JSON data
			page := response.text()
			start := page.index('"items":') or { -1 }
			end := page.last_index('}<') or { -1 }
			util.json_loads('{' + page#[start..end + 1])!
		}

		posts := data.at('items') or {
			x.log.debug('Server response: ${data}')
			return
		}

		if metadata {
			for post in posts.iter()! {
				post_id := post.at('id')!
				post.update(x.parse_entry_html(post_id)!)
				post.update(x.parse_entry_api(post_id)!)
				emit(post)!
			}
		} else {
			for post in posts.iter()! {
				urls := x.urls(post)!
				post.set('file_url', urls[0])
				post.set('_fallback', urls[1..])
				emit(post)!
			}
		}

		if !data.get('next').truthy() {
			return
		}
		pnum++
		params.set('p', pnum)
	}
}

fn (x &ZerochanTag) urls(post Value) ![]string {
	base := 'https://static.zerochan.net/.full.${post.at('id')!}.'
	return x.exts.map(base + it)
}

struct ZerochanImage {
	Zerochan
}

fn (mut x ZerochanImage) items() ! {
	booru.items(mut x)!
}

fn (mut x ZerochanImage) posts(emit Emit) ! {
	image_id := v(x.group(0))

	post := x.parse_entry_html(image_id) or {
		if status_of(err) in [404, 410] {
			exc := exception.get(err) or { return err }
			msg := text.extr(exc.response.text(), '<h2>', '<')
			if msg != '' {
				x.log.warning("'${msg}'")
			}
			return
		}
		return err
	}

	if x.config('metadata').truthy() {
		post.update(x.parse_entry_api(image_id)!)
	}
	emit(post)!
}

// status_of is the status of an HttpError, and 0 for any other error.
fn status_of(err IError) int {
	exc := exception.get(err) or { return 0 }
	return exc.status
}
