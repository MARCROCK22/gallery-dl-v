// Copyright 2023-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://vipergirls.to/
module vipergirls

import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }
import gallery_dl.xml

const base_pattern = r'(?:https?://)?(?:www\.)?(?:viper(?:(?:girls)?\.to|bb\.rocks|kats\.eu|ohilia\.art|proxy\.org|vault\.link)|planetviper\.club)'

// site is what the classes have in common.
const site = Class{
	category:             'vipergirls'
	root:                 'https://vipergirls.to'
	cookies_domain:       '.vipergirls.to'
	request_interval:     '0.5'
	request_interval_min: 0.2
}

pub const classes = [
	Class{
		...site
		name:        'VipergirlsThreadExtractor'
		subcategory: 'thread'
		pattern:     base_pattern + r'/threads/(\d+)(?:-[^/?#]+)?(/page\d+)?(?:$|#|\?(?!p=))'
		example:     'https://vipergirls.to/threads/12345-TITLE'
		new:         fn () Site {
			return &VipergirlsThread{}
		}
	},
	Class{
		...site
		name:        'VipergirlsPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/threads/(\d+)(?:-[^/?#]+)?\?p=\d+[^#]*#post(\d+)'
		example:     'https://vipergirls.to/threads/12345-TITLE?p=23456#post23456'
		new:         fn () Site {
			return &VipergirlsPost{}
		}
	},
]

const cookies_names = ['vg_userid', 'vg_password']

// Vipergirls is the base of the vipergirls extractors.
struct Vipergirls {
	extractor.Extractor
mut:
	thread_id string
	page      string // '/page2'
}

// ThreadSite is a site whose items() is thread_items().
interface ThreadSite {
	Site
mut:
	vipergirls() &Vipergirls
	posts() !&xml.Element
}

fn (mut x Vipergirls) vipergirls() &Vipergirls {
	return unsafe { &x }
}

fn (mut x Vipergirls) initialize() ! {
	mut domain := x.config('domain').str()
	if x.config('domain').truthy() {
		if pos := domain.index('://') {
			x.root = domain.trim_right('/')
			x.cookies_domain = '.' + domain[pos + 1..].trim('/')
		} else {
			domain = domain.trim('/')
			x.root = 'https://' + domain
			x.cookies_domain = '.' + domain
		}
	} else {
		x.root = 'https://viper.click'
		x.cookies_domain = '.viper.click'
	}
}

// thread_items is VipergirlsExtractor.items().
fn thread_items(mut s ThreadSite) ! {
	mut x := s.vipergirls()
	x.login()!
	root := s.posts()!

	x.kwdict.set('forum_title', title(root.idx(1)!))
	x.kwdict.set('thread_title', title(root.idx(2)!))
	x.kwdict.set('thread_id', x.thread_id)

	mut like := x.config('like').truthy()
	mut user_hash := ''
	if like {
		user_hash = root.idx(0)!.get('hash') or {
			return value.new_error('TypeError', "object of type 'NoneType' has no len()")
		}
		if user_hash.len_utf8() < 16 {
			x.log.warning('Login required to like posts')
			like = false
		}
	}

	mut posts := root.iter('post')
	order := x.config('order-posts').or_(v('')).str()
	if order != '' && order[0] !in [`d`, `r`] {
		if x.page != '' {
			skip := (text.parse_int(x.page[5..]) - 1) * 15
			if skip < 0 {
				return value.new_error('ValueError', 'Indices for islice() must be None or an integer: 0 <= x <= sys.maxsize.')
			}
			posts = if skip < posts.len { posts[int(skip)..].clone() } else { []&xml.Element{} }
		}
	} else {
		if x.page != '' {
			offset := text.parse_int(x.page[5..]) * 15
			if offset < posts.len {
				posts = posts[..int(offset)].clone()
			}
		}
		posts = posts.reverse()
	}

	for post in posts {
		images := post.children

		data := v(post.attrib)
		data.set('post_id', pop(data, 'id')!)
		data.set('post_num', pop(data, 'number')!)
		data.set('post_title', pop(data, 'title')!)
		data.set('count', images.len)
		pop(data, 'imagecount')!

		x.yield_directory(data)!
		if images.len > 0 {
			for i, image in images {
				data.set('num', i + 1)
				x.yield_queue(image.attrib['main_url'] or {
					return value.new_error('KeyError', "'main_url'")
				}, data)!
			}
			if like {
				x.like(data, user_hash)!
			}
		}
	}
}

fn title(element &xml.Element) Value {
	return v(element.get('title') or { return value.none_ })
}

// pop is data.pop(key).
fn pop(data Value, key string) !Value {
	val := data.at(key)!
	data.delete(key)
	return val
}

// request_api returns an element without children, which is false in Python, for a thread that is too
// large: upstream returns None.
fn (mut x Vipergirls) request_api(params Value) !&xml.Element {
	// https://vipergirls.to/threads/16459526-Viper-Ripper-API
	root := x.request_xml(x.root + '/vr.php', params: params)!

	second := root.idx(1)!
	if second.tag == 'error' {
		msg := second.get('details', '') or { '' }
		if value.slice(msg, 1).starts_with('hread too large') {
			return &xml.Element{}
		} else if msg.ends_with('Access Denied!') {
			return exception.auth_required(['username & password', 'authenticated cookies'],
				resource: 'thread'
				message:  msg
			)
		}
		return exception.abort(msg)
	}

	return root
}

fn (mut x Vipergirls) login() ! {
	if x.cookies_check(cookies_names) {
		return
	}

	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('vipergirls._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		},
			exp: 90 * 86400
			mem: false
		)!)
	}
}

fn (mut x Vipergirls) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	root := if x.root == 'https://viper.click' { x.cls.root } else { x.root }

	url := root + '/login.php?do=login'
	data := v({
		'vb_login_username': username
		'vb_login_password': password
		'do':                'login'
		'cookieuser':        '1'
	})

	response := x.request(url, method: 'POST', data: data)!
	if response.cookies.get_or('vg_password', '') == '' {
		return exception.authentication()
	}

	return extractor.cookie_dict(response.cookies)
}

// like gets the attributes of a post. Its 'id' is None: upstream has renamed it to 'post_id' before.
fn (mut x Vipergirls) like(post Value, user_hash string) ! {
	url := x.root + '/post_thanks.php'
	params := value.dict({
		'do':            v('post_thanks_add')
		'p':             post.get('id')
		'securitytoken': v(user_hash)
	})

	x.request(url, params: params, allow_redirects: false)!.close()
}

// VipergirlsThread is for vipergirls threads.
struct VipergirlsThread {
	Vipergirls
}

fn (mut x VipergirlsThread) items() ! {
	thread_items(mut x)!
}

fn (mut x VipergirlsThread) posts() !&xml.Element {
	x.thread_id, x.page = x.group(0), x.group(1)

	params := v({
		't': x.thread_id
	})
	small := x.request_api(params)!
	if small.len() > 0 {
		return small
	}

	x.log.info('Collecting posts of thread ${x.thread_id}')
	params.set('limit', '1000')
	mut thread_ := x.request_api(params)!
	if thread_.len() == 0 {
		return value.new_error('TypeError', "'NoneType' object is not subscriptable")
	}
	mut root := unsafe { thread_ }

	for {
		pager := root.idx(-2)!
		if pager.tag != 'pager' || pager.attrib['more'] != '1' {
			break
		}
		params.set('since', if next := pager.get('next_after') { v(next) } else { value.none_ })
		root = x.request_api(params)!
		if root.len() == 0 {
			return value.new_error('AttributeError', "'NoneType' object has no attribute 'iter'")
		}
		thread_.children << root.iter('post')
	}

	return thread_
}

// VipergirlsPost is for vipergirls posts.
struct VipergirlsPost {
	Vipergirls
}

fn (mut x VipergirlsPost) items() ! {
	thread_items(mut x)!
}

fn (mut x VipergirlsPost) posts() !&xml.Element {
	x.thread_id = x.group(0)
	return x.request_api(v({
		'p': x.group(1)
	}))!
}
