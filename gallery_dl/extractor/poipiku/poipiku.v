// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://poipiku.com/
module poipiku

import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?poipiku\.com'

// site is what the classes have in common.
const site = Class{
	category:         'poipiku'
	directory_fmt:    ['{category}', '{user_id} {user_name}']
	filename_fmt:     '{post_id}_{num}.{extension}'
	archive_fmt:      '{post_id}_{num}'
	root:             'https://poipiku.com'
	cookies_domain:   'poipiku.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'PoipikuUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?:IllustListPcV\.jsp\?PG=(\d+)&ID=)?(\d+)/?(?:$|[?&#])'
		example:     'https://poipiku.com/12345/'
		new:         fn () Site {
			return &PoipikuUser{}
		}
	},
	Class{
		...site
		name:        'PoipikuPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(\d+)/(\d+)'
		example:     'https://poipiku.com/12345/12345.html'
		new:         fn () Site {
			return &PoipikuPost{}
		}
	},
]

// State is what upstream keeps in the class PoipikuExtractor.
@[heap]
struct State {
mut:
	cookies_warning bool = true
}

const state_ = &State{}

fn state() &State {
	return unsafe { state_ }
}

// Poipiku is the base of the poipiku extractors.
struct Poipiku {
	extractor.Extractor
mut:
	headers  Value
	password Value
}

// PostsSite is a site whose items() is post_items().
interface PostsSite {
	Site
mut:
	poipiku() &Poipiku
	// posts emits the URLs or paths of the posts.
	posts(emit Emit) !
}

fn (mut x Poipiku) poipiku() &Poipiku {
	return unsafe { &x }
}

fn (mut x Poipiku) init() ! {
	x.cookies.set('LANG', 'en', x.cookies_domain)
	x.cookies.set('POIPIKU_CONTENTS_VIEW_MODE', '1', x.cookies_domain)
	x.headers = value.dict({
		'Accept':           v('application/json, text/javascript, */*; q=0.01')
		'X-Requested-With': v('XMLHttpRequest')
		'Origin':           v(x.root)
		'Referer':          value.none_
		'Sec-Fetch-Dest':   v('empty')
		'Sec-Fetch-Mode':   v('cors')
		'Sec-Fetch-Site':   v('same-origin')
	})
	x.password = x.config('passwords', v(''))
}

// post_items is PoipikuExtractor.items().
fn post_items(mut s PostsSite) ! {
	mut x := s.poipiku()
	logged_in := x.log_in()!

	s.posts(fn [mut x, logged_in] (path Value) ! {
		mut post_url := path.str()
		if post_url == '' {
			return value.new_error('IndexError', 'string index out of range')
		}
		if post_url[0] == `/` {
			post_url = x.root + post_url
		}
		page := x.request(post_url)!.text()
		mut extr := text.extract_from(page)
		parts := text.rsplit(post_url, '/', 2)
		post := value.new_dict()
		post.set('post_category', extr.get('<title>[', ']'))
		post.set('count', text.parse_int(extr.get('(', ' ')))
		post.set('post_id', parts[2].all_before('.'))
		post.set('user_id', parts[1])
		_, _, user_name := text.rpartition(extr.get('<h2 class="UserInfoUserName">', '</'), '>')
		post.set('user_name', text.unescape(user_name))
		post.set('description', text.unescape(extr.get('class="IllustItemDesc" >', '</h1>')))
		post.set('warning', false)
		post.set('password', false)
		post.set('requires', value.none_)
		post.set('original', logged_in)
		post.set('_http_headers', value.dict({
			'Referer': v(post_url)
		}))

		thumb := x.extract_thumb(post, mut extr)
		x.headers.set('Referer', post_url)

		if post.get('requires').truthy() && !post.get('password').truthy()
			&& extr.get('PasswordIcon', '>') != '' {
			post.set('password', true)
		}

		x.yield_directory(post)!
		files := if logged_in {
			x.extract_files_auth(post)!
		} else {
			x.extract_files_noauth(post, thumb, mut extr)!
		}
		for i, url in files {
			post.set('num', i + 1)
			x.yield_url(url, text.nameext_from_url(url, post))!
		}
	})!
}

// log_in is PoipikuExtractor.login(), which tells whether there is a user.
fn (mut x Poipiku) log_in() !bool {
	if x.cookies_check(['POIPIKU_LK']) {
		return true
	}

	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('poipiku._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		}, exp: 365 * 86400, mem: false)!)
		return true
	}

	mut shared := state()
	if shared.cookies_warning {
		x.log.warning("no 'POIPIKU_LK' cookie set")
		shared.cookies_warning = false
	}
	return false
}

fn (mut x Poipiku) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	url := x.root + '/f/LoginUserF.jsp'
	headers := {
		'X-Requested-With': 'XMLHttpRequest'
		'Origin':           x.root
		'Referer':          url
	}
	data := v({
		'EM': username
		'PW': password
	})
	response := x.request(url, method: 'POST', headers: headers, data: data)!

	key := response.cookies.get('POIPIKU_LK') or { '' }
	if key == '' {
		return exception.authentication()
	}
	return v({
		'POIPIKU_LK': key
	})
}

fn (mut x Poipiku) extract_thumb(post Value, mut extr text.ExtractFrom) string {
	mut thumb := ''

	for {
		img := extr.get('class="IllustItemThumbImg" src="', '"')

		if img == '' {
			return thumb
		} else if img.starts_with('https://cdn.poipiku.com/img/') {
			x.log.debug('${post.get('post_id')}: ${img}')
			match text.rextr(img, '/', '.') {
				'warning' { post.set('warning', true) }
				'publish_pass' { post.set('password', true) }
				'publish_login' { post.set('requires', 'login') }
				'publish_follower' { post.set('requires', 'follow') }
				'publish_t_rt' { post.set('requires', 'retweet') }
				else {}
			}
		} else if img.starts_with('https://img.poipiku.com/img/')
			|| img.starts_with('//img.poipiku.com/img/') || img.starts_with('/img/') {
			x.log.debug('${post.get('post_id')}: ${img}')
			if img.contains('/warning') {
				post.set('warning', true)
			}
		} else {
			thumb = img
		}
	}
	return thumb
}

fn (mut x Poipiku) extract_files_auth(post Value) ![]string {
	mut data := x.show_illust_detail(post)!

	if data.get('error_code').truthy() {
		data = x.show_append_file(post)!
		html := data.at('html')!.as_str('replace')!
		x.log.warning("${post.get('post_id')}: '${html.replace('<br/>', ' ')}'")
		return []
	}
	return text.extract_iter(data.at('html')!.str(), 'src="', '"')
}

fn (mut x Poipiku) extract_files_noauth(post Value, thumb string, mut extr text.ExtractFrom) ![]string {
	mut files := []string{}
	if thumb != '' {
		if extr.get('ShowAppendFile', '<') == '' {
			return [thumb]
		}
		files << thumb
	}

	data := x.show_append_file(post)!
	html := data.at('html')!
	if data.get('result_num').or_(v(0)).compare(v(0))! < 0 {
		x.log.warning("${post.get('post_id')}: '${html.as_str('replace')!.replace('<br/>', ' ')}'")
	}

	files << text.extract_iter(html.str(), 'class="IllustItemThumbImg" src="', '"')
	return files
}

fn (mut x Poipiku) show_illust_detail(post Value) !Value {
	url := x.root + '/f/ShowIllustDetailF.jsp'
	data := value.dict({
		'ID':  post.at('user_id')!
		'TD':  post.at('post_id')!
		'AD':  v('-1')
		'PAS': x.password
	})
	return x.request_json(url, method: 'POST', headers: x.headers, data: data, interval: false)!
}

fn (mut x Poipiku) show_append_file(post Value) !Value {
	url := x.root + '/f/ShowAppendFileF.jsp'
	data := value.dict({
		'UID': post.at('user_id')!
		'IID': post.at('post_id')!
		'PAS': x.password
		'MD':  v('0')
		'TWF': v('-1')
	})
	return x.request_json(url, method: 'POST', headers: x.headers, data: data, interval: false)!
}

// PoipikuUser is for posts from a poipiku user.
struct PoipikuUser {
	Poipiku
}

fn (mut x PoipikuUser) items() ! {
	post_items(mut x)!
}

fn (mut x PoipikuUser) posts(emit Emit) ! {
	mut pnum := text.parse_int(x.group(0))
	user_id := x.group(1)

	url := x.root + '/IllustListPcV.jsp'
	params := value.dict({
		'PG':  v(pnum)
		'ID':  v(user_id)
		'KWD': v('')
	})

	for {
		page := x.request(url, params: params)!.text()

		mut cnt := 0
		for path in text.extract_iter(page, 'class="IllustInfo" href="', '"') {
			emit(v(path))!
			cnt++
		}

		if cnt < 48 {
			return
		}
		pnum++
		params.set('PG', pnum)
	}
}

// PoipikuPost is for a poipiku post.
struct PoipikuPost {
	Poipiku
}

fn (mut x PoipikuPost) items() ! {
	post_items(mut x)!
}

fn (mut x PoipikuPost) posts(emit Emit) ! {
	emit(v('/${x.group(0)}/${x.group(1)}.html'))!
}
