// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.mangoxo.com/
module mangoxo

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category:       'mangoxo'
	root:           'https://www.mangoxo.com'
	cookies_domain: 'www.mangoxo.com'
}

pub const classes = [
	Class{
		...site
		name:          'MangoxoAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{channel[name]}', '{album[name]}']
		filename_fmt:  '{album[id]}_{num:>03}.{extension}'
		archive_fmt:   '{album[id]}_{num}'
		pattern:       r'(?:https?://)?(?:www\.)?mangoxo\.com/album/(\w+)'
		example:       'https://www.mangoxo.com/album/ID'
		new:           fn () Site {
			return &MangoxoAlbum{}
		}
	},
	Class{
		...site
		name:        'MangoxoChannelExtractor'
		subcategory: 'channel'
		pattern:     r'(?:https?://)?(?:www\.)?mangoxo\.com/(\w+)/album'
		example:     'https://www.mangoxo.com/USER/album'
		new:         fn () Site {
			return &MangoxoChannel{}
		}
	},
]

// State is what upstream keeps in the class MangoxoExtractor.
@[heap]
struct State {
mut:
	warning bool = true
}

const state_ = &State{}

fn state() &State {
	return unsafe { state_ }
}

// Mangoxo is the base of the mangoxo extractors.
struct Mangoxo {
	extractor.Extractor
}

fn (mut x Mangoxo) login() ! {
	username, password := x.get_auth_info()!
	mut s := state()
	if username != '' {
		x.cookies_update(x.cache('mangoxo._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		},
			exp: 3 * 3600
			mem: false
		)!)
	} else if s.warning {
		s.warning = false
		x.log.warning('Unauthenticated users cannot see more than 5 images per album')
	}
}

fn (mut x Mangoxo) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	page := x.request(x.root + '/login')!.text()
	token := text.extr(page, 'id="loginToken" value="', '"')

	headers := {
		'X-Requested-With': 'XMLHttpRequest'
		'Referer':          x.root + '/login'
	}
	response := x.request(x.root + '/api/login',
		method:  'POST'
		headers: headers
		data:    sign_by_md5(username, password, token)
	)!

	data := response.json()!
	if data.get('result').str() != '1' {
		msg := data.get('msg')
		return exception.authentication(if msg.truthy() { msg.str() } else { '' })
	}
	mut session := value.none_
	if cookie := x.cookies.get('SESSION') {
		session = v(cookie)
	}
	return value.dict({
		'SESSION': session
	})
}

fn sign_by_md5(username string, password string, token string) Value {
	// https://dns.mangoxo.com/libs/plugins/phoenix-ui/js/phoenix-ui.js
	mut params := [
		['username', username],
		['password', password],
		['token', token],
		['timestamp', i64(dt.time()).str()],
	]
	mut items := params.clone()
	items.sort(a[0] < b[0])
	mut query := items.map(it.join('=')).join('&')
	query += '&secretKey=340836904'
	params << ['sign', util.md5(query).to_upper()]
	return v(params.map(v(it)))
}

fn total_pages(page string) i64 {
	return text.parse_int(text.extr(page, 'total :', ','))
}

// MangoxoAlbum is for albums on mangoxo.com
struct MangoxoAlbum {
	Mangoxo
mut:
	album_id string
	num      int
}

fn (mut x MangoxoAlbum) setup() ! {
	x.album_id = x.group(0)
}

fn (mut x MangoxoAlbum) items() ! {
	x.login()!
	album_url := '${x.root}/album/${x.album_id}/'
	page := x.request(album_url)!.text()
	data := x.metadata(page)

	x.yield_directory(data)!

	data.set('extension', value.none_)
	x.images(album_url, page, fn [mut x, data] (item Value) ! {
		path := item.str()
		x.num++
		num := x.num
		data.set('num', num)
		data.set('id', text.parse_int(text.extr(path, '=', '&')))
		url := x.root + '/external/' + path.all_after_last('url=')
		x.yield_url(url, text.nameext_from_url(url, data))!
	})!
}

// metadata returns general metadata.
fn (x &MangoxoAlbum) metadata(page string) Value {
	mut extr := text.extract_from(page)
	title := extr.get('<img id="cover-img" alt="', '"')
	cid := extr.get('href="https://www.mangoxo.com/user/', '"')
	cname := extr.get('<img alt="', '"')
	cover := extr.get(' src="', '"')
	count := extr.get('id="pic-count">', '<')
	date := extr.get('class="fa fa-calendar"></i>', '<')
	descr := extr.get('<pre>', '</pre>')

	return value.dict({
		'channel': v({
			'id':    cid
			'name':  text.unescape(cname)
			'cover': cover
		})
		'album':   value.dict({
			'id':          v(x.album_id)
			'name':        v(text.unescape(title))
			'date':        v(dt.parse(text.strip(date), '%Y.%m.%d %H:%M'))
			'description': v(text.unescape(descr))
		})
		'count':   v(text.parse_int(count))
	})
}

// images emits all image URLs.
fn (mut x MangoxoAlbum) images(url string, first string, emit Emit) ! {
	mut page := first
	total := total_pages(page)
	mut num := 1

	for {
		for path in text.extract_iter(page, 'class="lightgallery-item" href="', '"') {
			emit(v(path))!
		}
		if num >= total {
			return
		}
		num++
		page = x.request(url + num.str())!.text()
	}
}

// MangoxoChannel is for all albums on a mangoxo channel
struct MangoxoChannel {
	Mangoxo
mut:
	user string
}

fn (mut x MangoxoChannel) setup() ! {
	x.user = x.group(0)
}

fn (mut x MangoxoChannel) items() ! {
	x.login()!
	mut num := 1
	mut total := i64(1)
	url := '${x.root}/${x.user}/album/'
	data := v({
		'_extractor': 'MangoxoAlbumExtractor'
	})

	for {
		page := x.request(url + num.str())!.text()

		for album in text.extract_iter(page, '<a class="link black" href="', '"') {
			x.yield_queue(album, data)!
		}

		if num == 1 {
			total = total_pages(page)
		}
		if num >= total {
			return
		}
		num++
	}
}
