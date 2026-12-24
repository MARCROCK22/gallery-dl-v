// Copyright 2022-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://8chan.moe/
module x8chan

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?8chan\.(moe|s[te]|cc)'

// site is what the classes have in common.
const site = Class{
	category: '8chan'
	root:     'https://8chan.moe'
}

pub const classes = [
	Class{
		...site
		name:          '_8chanThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{boardUri}', '{threadId} {subject[:50]}']
		filename_fmt:  '{postId}{num:?-//} {filename[:200]}.{extension}'
		archive_fmt:   '{boardUri}_{postId}_{num}'
		pattern:       base_pattern + r'/([^/?#]+)/(?:res|last)/(\d+)'
		example:       'https://8chan.moe/a/res/12345.html'
		new:           fn () Site {
			return &X8chanThread{}
		}
	},
	Class{
		...site
		name:        '_8chanBoardExtractor'
		subcategory: 'board'
		pattern:     base_pattern + r'/([^/?#]+)/(?:(\d+)\.html)?$'
		example:     'https://8chan.moe/a/'
		new:         fn () Site {
			return &X8chanBoard{}
		}
	},
]

struct X8chan {
	extractor.Extractor
}

fn (mut x X8chan) setup() ! {
	x.root = 'https://8chan.' + x.group(0)
}

// set_tos_cookie sets the cookie that accepts the terms of service.
fn (mut x X8chan) set_tos_cookie() ! {
	tos := x.cache('8chan.cookies_tos_name', fn [mut x] () !Value {
		return v(x.cookies_tos_name()!)
	})!
	x.cookies.set(tos.str(), '1', x.root[8..])
}

fn (mut x X8chan) cookies_tos_name() !string {
	domain := '8chan.' + x.group(0)
	for cookie in x.cookies.all() {
		if cookie.domain == domain && cookie.name.to_lower().starts_with('tos') {
			x.log.debug('TOS cookie name: ${cookie.name}')
			return cookie.name
		}
	}

	url := x.root + '/.static/pages/confirmed.html'
	headers := {
		'Referer': x.root + '/.static/pages/disclaimer.html'
	}
	response := x.request(url, headers: headers, allow_redirects: false)!

	for cookie in response.cookies.all() {
		if cookie.name.to_lower().starts_with('tos') {
			x.log.debug('TOS cookie name: ${cookie.name}')
			return cookie.name
		}
	}

	x.log.error('Unable to determin TOS cookie name')
	return 'TOS20250418'
}

fn (mut x X8chan) cookies_prepare() ! {
	// fetch captcha cookies
	// (necessary to download without getting interrupted)
	now := dt.now()
	url := x.root + '/captcha.js'
	params := {
		'd': now.strftime('%a %b %d %Y %H:%M:%S GMT+0000 (UTC)')
	}
	x.request(url, params: v(params))!.content()!

	// adjust cookies
	// - remove 'expires' timestamp
	// - move 'captchaexpiration' value forward by 1 month
	domain := x.root.all_after_last('/')
	for cookie in x.cookies.all() {
		if cookie.domain.ends_with(domain) {
			x.cookies.set_cookie(http.Cookie{
				...cookie
				expires: none
				value:   if cookie.name == 'captchaexpiration' {
					now.add(dt.timedelta(days: 30, seconds: 300))!.strftime('%a, %d %b %Y %H:%M:%S GMT')
				} else {
					cookie.value
				}
			})
		}
	}
}

struct X8chanThread {
	X8chan
mut:
	prepared bool // the cached cookies are those of this extractor itself
}

fn (mut x X8chanThread) items() ! {
	board, thread_id := x.group(1), x.group(2)
	x.set_tos_cookie()!

	// fetch thread data
	url := '${x.root}/${board}/res/${thread_id}.'
	x.session.headers.set('Referer', url + 'html')
	thread_ := x.request_json(url + 'json')!
	thread_.set('postId', thread_.at('threadId')!)
	thread_.set('_http_headers', {
		'Referer': url + 'html'
	})

	x.cookies_captcha() or {
		x.log.debug('Failed to fetch captcha cookies:  ${value.error_name(err)}: ${err.msg()}')
	}

	// download files
	posts := if thread_.has('posts') { thread_.pop('posts') } else { value.new_list() }
	x.yield_directory(thread_)!
	x.files(thread_, thread_)!
	for post in posts.iter()! {
		x.files(thread_, post)!
	}
}

// cookies_captcha is `self.cookies = self.cache(self.cookies_prepare, _key=None)`. For all threads but
// the first, these are the cookies of the first one. As upstream, this does not change those that the
// session sends, but only what is written to a cookies.txt file at the end.
fn (mut x X8chanThread) cookies_captcha() ! {
	cached := x.cache('8chan.cookies_prepare', fn [mut x] () !Value {
		x.cookies_prepare()!
		x.prepared = true
		return extractor.cookie_jar(x.cookies)
	})!
	if !x.prepared {
		x.cookies = http.new_cookie_jar()
		x.cookies_update(cached)
	}
}

// files sends the files of a post.
fn (mut x X8chanThread) files(thread_ Value, post Value) ! {
	files := post.pop('files')
	if !files.truthy() {
		return
	}
	thread_.update(post)
	for num, file in files.iter()! {
		file.update(thread_)
		file.set('num', num)
		file.set('_http_validate', value.func('_validate', fn (args []Value) !Value {
			return v(validate(args[0]))
		}))
		text.nameext_from_url(file.at('originalName')!.or_(v('')).str(), file)
		x.yield_url(x.root + file.at('path')!.to_str()!, file)!
	}
}

struct X8chanBoard {
	X8chan
}

fn (mut x X8chanBoard) items() ! {
	board := x.group(1)
	x.set_tos_cookie()!

	mut pnum := text.parse_int(x.group(2), 1)
	data := x.request_json('${x.root}/${board}/${pnum}.json')!
	mut threads := data.at('threads')!

	for {
		for thread_ in threads.iter()! {
			thread_.set('_extractor', '_8chanThreadExtractor')
			x.yield_queue('${x.root}/${board}/res/${thread_.at('threadId')!}.html', thread_)!
		}

		pnum++
		if v(pnum).compare(data.at('pageCount')!)! > 0 {
			return
		}
		threads = x.request_json('${x.root}/${board}/${pnum}.json')!.at('threads')!
	}
}

// validate tells whether a response is not the image that 8chan sends in place of a file.
fn validate(response Value) bool {
	headers := response.get('headers')
	return !(headers.get('expires') == v('0') && headers.get('content-length') == v('166')
		&& headers.get('content-type') == v('image/png'))
}
