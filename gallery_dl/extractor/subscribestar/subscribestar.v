// Copyright 2020-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.subscribestar.com/
module subscribestar

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Extractor, RequestArgs, Site }
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?subscribestar\.(com|art|adult)'

// site is what the classes have in common.
const site = Class{
	category:       'subscribestar'
	directory_fmt:  ['{category}', '{author_name}']
	filename_fmt:   '{post_id}_{id}.{extension}'
	archive_fmt:    '{id}'
	root:           'https://www.subscribestar.com'
	cookies_domain: '.subscribestar.com'
}

pub const classes = [
	Class{
		...site
		name:        'SubscribestarUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?!posts/)([^/?#]+)(?:\?([^#]+))?'
		example:     'https://www.subscribestar.com/USER'
		new:         fn () Site {
			return &SubscribestarUser{}
		}
	},
	Class{
		...site
		name:        'SubscribestarPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/posts/(\d+)'
		example:     'https://www.subscribestar.com/posts/12345'
		new:         fn () Site {
			return &SubscribestarPost{}
		}
	},
]

const cookies_names = ['_personalization_id']

// State is what upstream keeps in the class SubscribestarExtractor itself.
@[heap]
struct State {
mut:
	warning bool = true
}

const state_ = &State{}

fn state() &State {
	return unsafe { state_ }
}

// Subscriber is a class with its own posts() and _data_from_post().
interface Subscriber {
mut:
	// posts emits the HTML content of all relevant posts
	posts(emit Emit) !
	data_from_post(html string) Value
}

struct Subscribestar {
	Extractor
mut:
	item           string
	preview_warned bool
}

fn (mut x Subscribestar) setup() ! {
	tld := x.group(0)
	if tld != 'com' {
		x.root = 'https://subscribestar.${tld}'
		x.cookies_domain = '.subscribestar.${tld}'
		x.set_category(x.cls.category, x.cls.subcategory + '-adult')
	}
	x.item = x.group(1)
}

fn (mut x Subscribestar) init() ! {
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		return x.follow_request(url, a)!
	}
}

// post_items is items() with the methods of a class.
fn (mut x Subscribestar) post_items(mut s Subscriber) ! {
	x.login()!
	s.posts(fn [mut x, mut s] (post_html Value) ! {
		html := post_html.str()
		media := x.media_from_post(html)!
		data := s.data_from_post(html)

		mut content := data.get('content').str()
		if content.contains('<html><body>') {
			content = text.extr(content, '<body>', '</body>')
			data.set('content', content)
		}
		data.set('title', text.unescape(text.rextr(content, '<h1>', '</h1>')))

		x.yield_directory(data)!
		for i, item in media {
			item.update(data)
			item.set('num', i + 1)

			mut url := item.at('url')!.str()
			name := item.get('name').or_(item.get('original_filename'))
			if name.truthy() {
				text.nameext_from_name(name.str(), item)
			} else {
				text.nameext_from_url(url, item)
			}

			if v(url).idx(0)! == v('/') {
				url = x.root + url
			}
			x.yield_url(url, item)!
		}
	})!
}

// follow_request is request() of upstream's class.
fn (mut x Subscribestar) follow_request(first string, a RequestArgs) !&http.Response {
	mut url := first
	for {
		response := x.base_request(url, a)!

		if response.history.len > 0 && (response.url.contains('/verify_subscriber')
			|| response.url.contains('/age_confirmation_warning')) {
			return exception.abort('HTTP redirect to ' + response.url)
		}

		content := response.content()!
		if content.len < 250 {
			html := content.bytestr()
			if html.contains('>redirected<') {
				href := text.extr_opt(html, 'href="', '"') or {
					return value.new_error('AttributeError',
						"'str' object has no attribute 'decode'")
				}
				url = text.unescape(href)
				x.log.debug('HTML redirect message for ${url}')
				continue
			}
		}

		return response
	}
	return exception.abort()
}

fn (mut x Subscribestar) login() ! {
	if x.cookies_check(cookies_names) {
		return
	}

	username, password := x.get_auth_info()!
	if username != '' {
		key := value.tuple([v(username), v(x.cookies_domain)])
		x.cookies_update(x.cache('subscribestar._login_impl-${key}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password)!
		}, exp: 28 * 86400, mem: false)!)
	}

	mut s := state()
	if s.warning {
		if username == '' || !x.cookies_check(cookies_names) {
			x.log.warning("no '_personalization_id' cookie set")
		}
		s.warning = false
	}
}

fn (mut x Subscribestar) login_impl(username string, password util.Secret) !Value {
	x.log.info('Logging in as ${username}')

	if !x.root.ends_with('.com') {
		x.cookies.set('18_plus_agreement_generic', 'true', x.cookies_domain)
	}

	// load login page
	page := x.request(x.root + '/login')!.text()

	headers := {
		'Accept':           '*/*;q=0.5, text/javascript, application/javascript, ' +
			'application/ecmascript, application/x-ecmascript'
		'Referer':          x.root + '/login'
		'X-CSRF-Token':     text.unescape(text.extr(page, '<meta name="csrf-token" content="',
			'"'))
		'Content-Type':     'application/x-www-form-urlencoded; charset=UTF-8'
		'X-Requested-With': 'XMLHttpRequest'
	}

	// submit username / email
	mut response := x.request(x.root + '/session.json',
		method:  'POST'
		headers: headers
		data:    v({
			'email': username
		})
		fatal:   .no
	)!
	x.check_errors(response)!

	// submit password
	response = x.request(x.root + '/session/password.json',
		method:  'POST'
		headers: headers
		data:    v({
			'password': password.str()
		})
		fatal:   .no
	)!
	x.check_errors(response)!

	// return cookies
	return extractor.cookie_dict(response.cookies)
}

fn (x &Subscribestar) check_errors(response &http.Response) ! {
	errors := response.json()!.get('errors')
	if errors.truthy() {
		x.log.debug(errors.str())
		if errors.is_dict() {
			return exception.authentication('"${errors.values().last()}"')
		}
		return exception.authentication()
	}
}

fn (mut x Subscribestar) pagination(first string, params Value, emit Emit) ! {
	needle_next_page := 'data-role="infinite_scroll-next_page" href="'
	mut page := x.request(first, params: params)!.text()

	for {
		posts := page.split('<div class="post ')[1..]
		if posts.len == 0 {
			return
		}
		for post in posts {
			emit(v(post))!
		}

		url := text.extr(posts.last(), needle_next_page, '"')
		if url == '' {
			return
		}
		page = x.request_json(x.root + text.unescape(url))!.at('html')!.as_str('split')!
	}
}

fn (mut x Subscribestar) media_from_post(html string) ![]Value {
	mut media := []Value{}

	gallery := text.extr(html, 'data-gallery="', '"')
	if gallery != '' {
		for item in util.json_loads(text.unescape(gallery))!.iter()! {
			if item.at('url')!.contains('/previews') {
				x.warn_preview()
			} else {
				media << item
			}
		}
	}

	attachments := text.extr(html, 'class="uploads-docs"', 'class="post-edit_form"')
	if attachments != '' {
		for att in re.re(r'class="doc_preview[" ]').split(attachments)[1..] {
			media << value.dict({
				'id':   v(text.parse_int(text.extr(att, 'data-upload-id="', '"')))
				'name': v(text.unescape(text.extr(att, 'doc_preview-title">', '<')))
				'url':  v(text.unescape(text.extr(att, 'href="', '"')))
				'type': v('attachment')
			})
		}
	}

	audios := text.extr(html, 'class="uploads-audios"', 'class="post-edit_form"')
	if audios != '' {
		for audio in re.re(r'class="audio_preview-data[" ]').split(audios)[1..] {
			media << value.dict({
				'id':   v(text.parse_int(text.extr(audio, 'data-upload-id="', '"')))
				'name': v(text.unescape(text.extr(audio, 'audio_preview-title">', '<')))
				'url':  v(text.unescape(text.extr(audio, 'src="', '"')))
				'type': v('audio')
			})
		}
	}

	return media
}

fn (mut x Subscribestar) data_from_post(html string) Value {
	mut extr := text.extract_from(html)
	post_id := text.parse_int(extr.get('data-id="', '"'))
	author_id := text.parse_int(extr.get('data-user-id="', '"'))
	author_name := text.unescape(extr.get('href="/', '"'))
	author_nick := text.unescape(extr.get('>', '<'))
	date := extr.get('class="post-date">', '</').all_after_last('>')
	return value.dict({
		'post_id':     v(post_id)
		'author_id':   v(author_id)
		'author_name': v(author_name)
		'author_nick': v(author_nick)
		'date':        v(parse_datetime(date))
		'content':     v(extract_content(mut extr))
		'tags':        v(extract_tags(mut extr))
	})
}

fn extract_content(mut extr text.ExtractFrom) string {
	return text.strip(extr.get('<div class="post-content" data-role="post_content-text">',
		'</div><div class="post-uploads for-youtube"'))
}

fn extract_tags(mut extr text.ExtractFrom) []string {
	return text.extract_iter(extr.get('<div class="post_tags for-post">',
		'<div class="post-actions">'), '?tag=', '"')
}

// parse_datetime parses the date of a post. Upstream also has the format '%B %d, %Y %I:%M %p', but
// never tries it: it looks for a parse_datetime() that returns its argument, which no longer happens.
fn parse_datetime(date string) value.DateTime {
	return dt.parse(date.trim_string_left('Updated on '), '%b %d, %Y %I:%M %p')
}

fn (mut x Subscribestar) warn_preview() {
	if !x.preview_warned {
		x.log.warning('Preview image detected')
		x.preview_warned = true
	}
}

// SubscribestarUser extracts media from a subscribestar user.
struct SubscribestarUser {
	Subscribestar
}

fn (mut x SubscribestarUser) items() ! {
	x.post_items(mut x)!
}

fn (mut x SubscribestarUser) posts(emit Emit) ! {
	url := '${x.root}/${x.group(1)}'

	mut params := value.none_
	if x.has_group(2) {
		params = text.parse_query(x.group(2))
		if params.has('tag') {
			x.kwdict.set('search_tags', params.get('tag'))
		}
	}

	x.pagination(url, params, emit)!
}

// SubscribestarPost extracts media from a single subscribestar post.
struct SubscribestarPost {
	Subscribestar
}

fn (mut x SubscribestarPost) items() ! {
	x.post_items(mut x)!
}

fn (mut x SubscribestarPost) posts(emit Emit) ! {
	emit(v(x.request('${x.root}/posts/${x.item}')!.text()))!
}

fn (mut x SubscribestarPost) data_from_post(html string) Value {
	mut extr := text.extract_from(html)
	post_id := text.parse_int(extr.get('data-id="', '"'))
	date := extr.get('<div class="section-title_date">', '<')
	content := extract_content(mut extr)
	tags := extract_tags(mut extr)
	author_name := text.unescape(extr.get('class="star_link" href="/', '"'))
	author_id := text.parse_int(extr.get('data-user-id="', '"'))
	author_nick := text.unescape(extr.get('alt="', '"'))
	return value.dict({
		'post_id':     v(post_id)
		'date':        v(parse_datetime(date))
		'content':     v(content)
		'tags':        v(tags)
		'author_name': v(author_name)
		'author_id':   v(author_id)
		'author_nick': v(author_nick)
	})
}
