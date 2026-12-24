// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.erome.com/
module erome

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.|[a-z]{2}\.)?erome\.com'

// site is what the classes have in common.
const site = Class{
	category:      'erome'
	parent:        true
	directory_fmt: ['{category}', '{user}']
	filename_fmt:  '{album_id} {title} {num:>02}.{extension}'
	archive_fmt:   '{album_id}_{num}'
	root:          'https://www.erome.com'
}

pub const classes = [
	Class{
		...site
		name:        'EromeAlbumExtractor'
		subcategory: 'album'
		pattern:     base_pattern + r'/a/(\w+)'
		example:     'https://www.erome.com/a/ID'
		new:         fn () Site {
			return &EromeAlbum{}
		}
	},
	Class{
		...site
		name:        'EromeUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?!a/|search\?)([^/?#]+)(?:/?\?([^#]+))?'
		example:     'https://www.erome.com/USER'
		new:         fn () Site {
			return &EromeUser{}
		}
	},
	Class{
		...site
		name:        'EromeSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search/?\?(q=[^#]+)'
		example:     'https://www.erome.com/search?q=QUERY'
		new:         fn () Site {
			return &EromeSearch{}
		}
	},
]

struct Erome {
	extractor.Extractor
mut:
	load_cookies bool = true
}

fn (mut x Erome) init() ! {
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		return x.checked_request(url, a)!
	}
}

// queue_albums is EromeExtractor.items(), for the albums of _pagination().
fn (mut x Erome) queue_albums(url string, params Value) ! {
	base := x.root + '/a/'
	data := v({
		'_extractor': 'EromeAlbumExtractor'
	})
	x.pagination(url, params, fn [mut x, base, data] (album_id Value) ! {
		x.yield_queue(base + album_id.str(), data)!
	})!
}

// checked_request is request() of upstream's class, which tries again after a page that says to wait.
fn (mut x Erome) checked_request(url string, a RequestArgs) !&http.Response {
	if x.load_cookies {
		x.load_cookies = false
		x.cookies_update(x.cache('erome._cookie_cache', fn () !Value {
			return new_list()
		}, mem: false)!)
	}

	for _ in 0 .. 5 {
		response := x.base_request(url, a)!
		if response.cookies.len() > 0 {
			// upstream reads them with another key, and never finds them
			x.cache_update('erome._cookie_cache-None', extractor.cookie_dict(response.cookies))
		}
		if !response.content()!#[..600].bytestr().contains('<title>Please wait a few moments</title>') {
			return response
		}
		x.sleep(5.0, 'check')
	}
	return value.new_error('AttributeError', "'NoneType' object has no attribute 'text'")
}

fn (mut x Erome) pagination(url string, params Value, emit Emit) ! {
	album := re.re(classes[0].pattern)

	for pnum := text.parse_int(params.get('page'), 1); true; pnum++ {
		params.set('page', i64(pnum))
		page := x.request(url, params: params)!.text()

		mut album_ids := []string{}
		for i, album_id in album.findall(page) {
			if i % 2 == 0 {
				album_ids << album_id
			}
		}
		for album_id in album_ids {
			emit(v(album_id))!
		}

		if album_ids.len < 36 {
			return
		}
	}
}

struct EromeAlbum {
	Erome
}

fn (mut x EromeAlbum) items() ! {
	album_id := x.group(0)
	mut url := '${x.root}/a/${album_id}'

	response := x.request(url) or {
		exc := exception.get(err) or { return err }
		if !exc.kind.is_a(.http) {
			return err
		}
		msg := if exc.status == 410 {
			text.extr(exc.response.text(), '<h1>', '<')
		} else {
			'Unable to fetch album page'
		}
		return exception.abort('${album_id}: ${msg} (${err.msg()})')
	}
	page := response.text()

	title, title_end := text.extract(page, 'property="og:title" content="', '"')
	profile := text.index(page, '<div class="user-profile', title_end) or {
		return value.new_error('ValueError', 'substring not found')
	}
	user, user_end := text.extract(page, 'href="https://www.erome.com/', '"', profile)
	tags, _ := text.extract(page, '<p class="mt-10"', '</p>', user_end)

	mut urls := []string{}
	// V bug: https://github.com/vlang/v/issues/35898 (`Value{}`)
	mut date := value.none_
	groups := page.split('<div class="media-group"')
	for group in groups[1..] {
		url = text.extr(group, '<source src="', '"')
		if url == '' {
			url = text.extr(group, 'data-src="', '"')
		}
		if url != '' {
			urls << url
		}
		if !date.truthy() {
			ts := text.extr(group, '?v=', '"')
			if ts.len_utf8() > 1 {
				date = v(dt.parse_ts(ts))
			}
		}
	}

	if title_end == 0 || user_end == profile {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}
	data := value.dict({
		'album_id':      v(album_id)
		'title':         v(text.unescape(title))
		'user':          v(text.unquote(user))
		'count':         v(urls.len)
		'date':          date
		'tags':          v(text.extract_iter(tags, '?q=', '"').map(it.replace('+', ' ')))
		// the last URL from above, as upstream has it
		'_http_headers': v({
			'Referer': url
		})
	})

	x.yield_directory(data)!
	for i, file_url in urls {
		data.set('num', i + 1)
		x.yield_url(file_url, text.nameext_from_url(file_url, data))!
	}
}

struct EromeUser {
	Erome
}

fn (mut x EromeUser) items() ! {
	url := '${x.root}/${x.group(0)}'

	params := text.parse_query(x.group(1))
	if !params.has('t') && !x.config('reposts', v(false)).truthy() {
		params.set('t', 'posts')
	}

	x.queue_albums(url, params)!
}

struct EromeSearch {
	Erome
}

fn (mut x EromeSearch) items() ! {
	url := x.root + '/search'
	params := text.parse_query(x.group(0))
	x.queue_albums(url, params)!
}
