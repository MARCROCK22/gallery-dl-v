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

// cache_key is the key under which upstream's cache() has the value of a function: its name and its
// first argument. The functions here have none, so that every extractor ends with this error.
fn cache_key(func string, args ...string) !string {
	arg := args[0] or { return value.new_error('IndexError', 'tuple index out of range') }
	return '8chan.${func}-${arg}'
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
}

fn (mut x X8chanThread) items() ! {
	tos := x.cache(cache_key('cookies_tos_name')!, fn [mut x] () !Value {
		return v(x.cookies_tos_name()!)
	}, mem: false)!
	x.thread_items(tos.str())!
}

// thread_items is items() with the name of the TOS cookie.
fn (mut x X8chanThread) thread_items(tos string) ! {
	board, thread_id := x.group(1), x.group(2)
	x.cookies.set(tos, '1', x.root[8..])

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

fn (mut x X8chanThread) cookies_captcha() ! {
	x.cookies_update(x.cache(cache_key('cookies_prepare')!, fn [mut x] () !Value {
		x.cookies_prepare()!
		return extractor.cookie_jar(x.cookies)
	})!)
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
	tos := x.cache(cache_key('cookies_tos_name')!, fn [mut x] () !Value {
		return v(x.cookies_tos_name()!)
	})!
	x.board_items(tos.str())!
}

// board_items is items() with the name of the TOS cookie.
fn (mut x X8chanBoard) board_items(tos string) ! {
	board := x.group(1)
	x.cookies.set(tos, '1', x.root[8..])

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
