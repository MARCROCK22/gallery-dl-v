// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.pillowfort.social/
module pillowfort

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?www\.pillowfort\.social'

// site is what the classes have in common.
const site = Class{
	category:       'pillowfort'
	directory_fmt:  ['{category}', '{username}']
	filename_fmt:   '{post_id} {title|original_post[title]:?/ /}{num:>02}.{extension}'
	archive_fmt:    '{id}'
	root:           'https://www.pillowfort.social'
	cookies_domain: 'www.pillowfort.social'
}

pub const classes = [
	Class{
		...site
		name:        'PillowfortPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/posts/(\d+)'
		example:     'https://www.pillowfort.social/posts/12345'
		new:         fn () Site {
			return &Post{}
		}
	},
	Class{
		...site
		name:        'PillowfortUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?!posts/)([^/?#]+(?:/tagged/[^/?#]+)?)'
		example:     'https://www.pillowfort.social/USER'
		new:         fn () Site {
			return &User{}
		}
	},
]

const inline_images = re.re(r'src="(https://img\d+\.pillowfort\.social/posts/[^"]+)')

// Pillowfort is the base of the pillowfort extractors.
struct Pillowfort {
	extractor.Extractor
mut:
	item     string
	inline   bool
	reblogs  bool
	external bool
}

fn (mut x Pillowfort) setup() ! {
	x.item = x.group(0)
}

// start is what upstream's items() does before its loop.
fn (mut x Pillowfort) start() ! {
	x.login()!
	x.inline = x.config('inline', v(true)).truthy()
	x.reblogs = x.config('reblogs', v(false)).truthy()
	x.external = x.config('external', v(false)).truthy()
}

// post_items sends the files of a post: the loop of upstream's items().
fn (mut x Pillowfort) post_items(post Value) ! {
	if post.has('original_post') && !x.reblogs {
		return
	}

	files := post.at('media')!
	post.delete('media')
	if x.inline {
		content := post.at('content')!
		if !content.is_str() {
			return value.new_error('TypeError', 'expected string or bytes-like object')
		}
		for url in inline_images.findall(content.s) {
			files.push(value.dict({
				'url': v(url)
			}))
		}
	}

	post.set('date', dt.parse_iso(post.at('created_at')!))
	post.set('post_id', post.at('id')!)
	post.delete('id')
	post.set('count', files.len())
	x.yield_directory(post)!

	post.set('num', 0)
	for file in files.iter()! {
		url := file.at('url')!.or_(file.get('b2_lg_url'))
		if !url.truthy() {
			continue
		}

		queue := file.get('embed_code').truthy()
		if queue {
			if !x.external {
				continue
			}
		} else {
			post.set('num', post.get('num').int() + 1)
		}

		post.update(file)
		text.nameext_from_url(url.str(), post)
		hash, _, filename := text.partition(post.get('filename').str(), '_')
		post.set('hash', hash)
		post.set('filename', filename)

		if !file.has('id') {
			post.set('id', hash)
		}
		if file.has('created_at') {
			post.set('date', dt.parse_iso(file.at('created_at')!))
		}

		if queue {
			x.yield_queue(url.str(), post)!
		} else {
			x.yield_url(url.str(), post)!
		}
	}
}

fn (mut x Pillowfort) login() ! {
	if _ := x.cookies.get('_Pf_new_session', x.cookies_domain) {
		return
	}
	if _ := x.cookies.get('remember_user_token', x.cookies_domain) {
		return
	}

	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('pillowfort._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		},
			exp: 14 * 86400
			mem: false
		)!)
	}
}

fn (mut x Pillowfort) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	url := 'https://www.pillowfort.social/users/sign_in'
	page := x.request(url)!.text()
	auth := text.extr(page, 'name="authenticity_token" value="', '"')

	headers := {
		'Origin':  x.root
		'Referer': url
	}
	data := value.dict({
		'utf8':               v('✓')
		'authenticity_token': v(auth)
		'user[email]':        v(username)
		'user[password]':     v(password)
		'user[remember_me]':  v('1')
	})
	response := x.request(url, method: 'POST', headers: headers, data: data)!

	if response.history.len == 0 {
		return exception.authentication()
	}

	return extractor.cookie_dict(response.history[0].cookies)
}

// Post is for a single pillowfort post
struct Post {
	Pillowfort
}

fn (mut x Post) items() ! {
	x.start()!
	x.post_items(x.request_json('${x.root}/posts/${x.item}/json/')!)!
}

// User is for all posts of a pillowfort user
struct User {
	Pillowfort
}

fn (mut x User) items() ! {
	x.start()!
	x.posts(fn [mut x] (post Value) ! {
		x.post_items(post)!
	})!
}

fn (mut x User) posts(emit Emit) ! {
	url := '${x.root}/${x.item}/json/'
	mut page := 1

	for {
		data := x.request_json(url,
			params: value.dict({
				'p': v(page)
			})
		)!
		posts := data.at('posts')!

		for post in posts.iter()! {
			emit(post)!
		}

		pages := (data.at('total_count')!.int() - 1) / 20 + 1
		if posts.len() == 0 || page >= pages {
			break
		}
		page++
	}
}
