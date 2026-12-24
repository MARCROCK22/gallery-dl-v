// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://seiga.nicovideo.jp/
module seiga

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, new_list, v }

// site is what the classes have in common.
const site = Class{
	category:       'seiga'
	archive_fmt:    '{image_id}'
	root:           'https://seiga.nicovideo.jp'
	cookies_domain: '.nicovideo.jp'
}

pub const classes = [
	Class{
		...site
		name:          'SeigaUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user[id]}']
		filename_fmt:  '{category}_{user[id]}_{image_id}.{extension}'
		pattern:       r'(?:https?://)?(?:www\.|(?:sp\.)?seiga\.)?nicovideo\.jp/user/illust/(\d+)(?:\?(?:[^&]+&)*sort=([^&#]+))?'
		example:       'https://seiga.nicovideo.jp/user/illust/12345'
		new:           fn () Site {
			return &SeigaUser{}
		}
	},
	Class{
		...site
		name:         'SeigaImageExtractor'
		subcategory:  'image'
		filename_fmt: '{category}_{image_id}.{extension}'
		pattern:      r'(?:https?://)?(?:(?:seiga\.|www\.)?nicovideo\.jp/(?:seiga/im|image/source/)|sp\.seiga\.nicovideo\.jp/seiga/#!/im|lohas\.nicoseiga\.jp/(?:thumb|(?:priv|o)/[^/]+/\d+)/)(\d+)'
		example:      'https://seiga.nicovideo.jp/seiga/im12345'
		new:          fn () Site {
			return &SeigaImage{}
		}
	},
]

const cookies_names = ['user_session']

// SeigaSite is what SeigaExtractor.items() calls.
interface SeigaSite {
	Site
mut:
	start_image int
	// get_images emits metadata, and then the images.
	get_images(emit Emit) !
	// get_image_url gets the url for an image with id 'image_id'.
	get_image_url(image_id string) !string
}

struct Seiga {
	extractor.Extractor
mut:
	start_image int
}

// image_items is SeigaExtractor.items().
fn image_items(mut s SeigaSite) ! {
	mut x := s.base()
	s.login()!

	data := new_dict()
	skipped := new_list()
	s.get_images(fn [mut x, mut s, data, skipped] (image Value) ! {
		if data.len() == 0 {
			data.update(image)
			x.yield_directory(data)!
			return
		}
		if skipped.len() < s.start_image {
			skipped.push(value.none_)
			return
		}
		data.update(image)
		data.set('extension', value.none_)
		x.yield_url(s.get_image_url(data.at('image_id')!.str())!, data)!
	})!
}

fn (mut x Seiga) get_image_url(image_id string) !string {
	url := '${x.root}/image/source/${image_id}'
	location := x.request_location(url, notfound: 'image')!
	if location.contains('nicovideo.jp/login') {
		return exception.abort('HTTP redirect to login page (${location.all_before('?')})')
	}
	return location.replace_once('/o/', '/priv/')
}

fn (mut x Seiga) login() ! {
	if x.cookies_check(cookies_names) {
		return
	}

	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('seiga._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		}, exp: 365 * 86400, mem: false)!)
		return
	}

	return exception.authorization("username & password or 'user_session' cookie required")
}

fn (mut x Seiga) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	root := 'https://account.nicovideo.jp'
	mut response := x.request(root + '/login?site=seiga')!
	mut page := response.text()

	mut data := value.dict({
		'mail_tel': v(username)
		'password': v(password)
	})
	mut url := root + text.unescape(text.extr(page, '<form action="', '"'))
	response = x.request(url, method: 'POST', data: data)!

	if response.url.contains('message=cant_login') {
		return exception.authentication()
	}

	if response.url.contains('/mfa') {
		page = response.text()
		email := text.extr(page, 'class="userAccount">', '<')
		code := x.input_value('Email Confirmation Code (${email}): ')!

		data = value.dict({
			'otp':         code
			'loginBtn':    v('Login')
			'device_name': v('gdl')
		})
		url = root + text.unescape(text.extr(page, '<form action="', '"'))
		response = x.request(url, method: 'POST', data: data)!

		if response.history.len == 0
			&& response.content()!.bytestr().contains('Confirmation code is incorrect') {
			return exception.authentication('Incorrect Confirmation Code')
		}
	}

	cookies := new_dict()
	for cookie in x.cookies.all() {
		if cookie.expires or { 0 } != 0 && cookie.domain == x.cookies_domain {
			cookies.set(cookie.name, cookie.value)
		}
	}
	return cookies
}

// SeigaUser is for images of a user from seiga.nicovideo.jp.
struct SeigaUser {
	Seiga
mut:
	user_id    string
	order      Value
	start_page int
}

fn (mut x SeigaUser) setup() ! {
	x.user_id = x.group(0)
	x.order = if x.has_group(1) { v(x.group(1)) } else { value.none_ }
	x.start_page = 1
}

fn (mut x SeigaUser) skip_files(num int) !int {
	x.start_page += num / 40
	x.start_image += num % 40
	return num
}

fn (mut x SeigaUser) items() ! {
	image_items(mut x)!
}

// get_metadata collects metadata from 'page'.
fn (mut x SeigaUser) get_metadata(page string) !Value {
	data, _ := text.extract_all(page, [
		['name', '<img alt="', '"'],
		['msg', '<li class="user_message">', '</li>'],
		['', '<span class="target_name">すべて</span>', ''],
		['count', '<span class="count ">', '</span>'],
	])

	if !data.get('name').truthy() && page.contains('ユーザー情報が取得出来ませんでした') {
		return exception.not_found('user')
	}

	return value.dict({
		'user':  value.dict({
			'id':      v(text.parse_int(x.user_id))
			'name':    data.get('name')
			'message': v(text.strip(data.get('msg').s))
		})
		'count': v(text.parse_int(data.get('count')))
	})
}

fn (mut x SeigaUser) get_images(emit Emit) ! {
	url := '${x.root}/user/illust/${x.user_id}'
	mut pnum := x.start_page
	params := value.dict({
		'sort':   x.order
		'page':   v(pnum)
		'target': v('illust_all')
	})

	for {
		page := x.request(url, params: params)!.text()

		if pnum == x.start_page {
			emit(x.get_metadata(page)!)!
		}

		infos := text.extract_iter(page, '<li class="list_item', '</a></li> ')
		for info in infos {
			data, _ := text.extract_all(info, [
				['image_id', '/seiga/im', '"'],
				['title', '<li class="title">', '</li>'],
				['views', '</span>', '</li>'],
				['comments', '</span>', '</li>'],
				['clips', '</span>', '</li>'],
			])
			for key in ['image_id', 'views', 'comments', 'clips'] {
				data.set(key, text.parse_int(data.get(key)))
			}
			emit(data)!
		}

		if infos.len < 40 {
			return
		}
		pnum++
		params.set('page', pnum)
	}
}

// SeigaImage is for single images from seiga.nicovideo.jp.
struct SeigaImage {
	Seiga
mut:
	image_id string
}

fn (mut x SeigaImage) setup() ! {
	x.image_id = x.group(0)
}

fn (mut x SeigaImage) skip_files(num int) !int {
	x.start_image += num
	return num
}

fn (mut x SeigaImage) items() ! {
	image_items(mut x)!
}

fn (mut x SeigaImage) get_images(emit Emit) ! {
	x.cookies.set('skip_fetish_warning', '1', 'seiga.nicovideo.jp')

	url := '${x.root}/seiga/im${x.image_id}'
	page := x.request(url, notfound: x.cls.subcategory)!.text()

	data, _ := text.extract_all(page, [
		['date', '<li class="date"><span class="created">', '<'],
		['title', '<h1 class="title">', '</h1>'],
		['description', '<p class="discription">', '</p>'],
	])

	user, _ := text.extract_all(page, [
		['id', '<a href="/user/illust/', '"'],
		['name', '<span itemprop="title">', '<'],
	])
	data.set('user', user)

	data.set('description', text.remove_html(data.get('description').s))
	data.set('image_id', text.parse_int(x.image_id))
	data.set('date', dt.parse(data.at('date')!.to_str()! + ':00+0900', '%Y年%m月%d日 %H:%M:%S%z'))

	emit(data)!
	emit(data)!
}
