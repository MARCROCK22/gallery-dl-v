// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.slickpic.com/
module slickpic

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?([\w-]+)\.slickpic\.com'

// site is what the classes have in common.
const site = Class{
	category: 'slickpic'
}

pub const classes = [
	Class{
		...site
		name:          'SlickpicAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{user[name]}', '{album[id]} {album[title]}']
		filename_fmt:  '{num:>03}_{id}{title:?_//}.{extension}'
		archive_fmt:   '{id}'
		pattern:       base_pattern + '/albums/([^/?#]+)'
		example:       'https://USER.slickpic.com/albums/TITLE/'
		new:           fn () Site {
			return &SlickpicAlbum{}
		}
	},
	Class{
		...site
		name:        'SlickpicUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '(?:/gallery)?/?(?:\$|[?#])'
		example:     'https://USER.slickpic.com/'
		new:         fn () Site {
			return &SlickpicUser{}
		}
	},
]

struct Slickpic {
	extractor.Extractor
mut:
	user string
}

fn (mut x Slickpic) setup() ! {
	x.user = x.group(0)
	x.root = 'https://${x.user}.slickpic.com'
}

// SlickpicAlbum is for albums on slickpic.com.
struct SlickpicAlbum {
	Slickpic
mut:
	album string
}

fn (mut x SlickpicAlbum) setup() ! {
	x.Slickpic.setup()!
	x.album = x.group(1)
}

fn (mut x SlickpicAlbum) items() ! {
	info := x.metadata()!
	imgs := x.images(info)!

	data := value.dict({
		'album': value.dict({
			'id':    v(text.parse_int(info['aid']))
			'title': v(text.unescape(info['title']))
		})
		'user':  value.dict({
			'id':   v(text.parse_int(info['uid']))
			'name': v(text.unescape(info['user']))
			'nick': v(x.user)
		})
		'count': v(imgs.len)
	})

	x.yield_directory(data)!
	for i, img in imgs {
		fname := img.at('fname')!.to_str()!
		url := img.at('url_rsz')!.to_str()! + '/o/' + fname
		file := text.nameext_from_url(fname, value.dict({
			'url':         v(url)
			'num':         v(i + 1)
			'id':          v(text.parse_int(img.at('id')!))
			'width':       v(text.parse_int(img.at('width')!))
			'height':      v(text.parse_int(img.at('height')!))
			'title':       img.at('title')!
			'description': img.at('descr')!
		}))
		file.update(data)
		x.yield_url(url, file)!
	}
}

fn (mut x SlickpicAlbum) metadata() !map[string]string {
	url := '${x.root}/albums/${x.album}/?wallpaper'
	mut extr := text.extract_from(x.request(url)!.text())

	title, _, user := text.rpartition(text.unescape(extr.get('<title>', '</title>')), ' by ')

	return {
		'title': title
		'user':  user
		'tk':    extr.get('tk = "', '"')
		'shd':   extr.get('shd = "', '"')
		'aid':   extr.get('data-aid="', '"')
		'uid':   extr.get('data-uid="', '"')
	}
}

fn (mut x SlickpicAlbum) images(info map[string]string) ![]Value {
	url := x.root + '/xhr/photo/get/list'
	data := value.dict({
		'tm':     v(dt.time())
		'tk':     v(info['tk'])
		'shd':    v(info['shd'])
		'aid':    v(info['aid'])
		'uid':    v(info['uid'])
		'col':    v('0')
		'sys':    v(x.album)
		'vw':     v('1280')
		'vh':     v('1024')
		'skey':   v('')
		'viewer': v('false')
		'pub':    v('1')
		'sng':    v('0')
		'whq':    v('1')
	})
	return x.request_json(url, method: 'POST', data: data)!.at('list')!.iter()!
}

struct SlickpicUser {
	Slickpic
}

fn (mut x SlickpicUser) items() ! {
	page := x.request(x.root + '/gallery?viewer')!.text()
	data := v({
		'_extractor': 'SlickpicAlbumExtractor'
	})
	base := x.root + '/albums/'

	for album in text.extract_iter(page, 'href="' + base, '"') {
		x.yield_queue(base + album, data)!
	}
}
