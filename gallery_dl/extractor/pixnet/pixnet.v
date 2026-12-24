// Copyright 2016-2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.pixnet.net/
module pixnet

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?(?!www\.)([\w-]+)\.pixnet.net'

// site is what the classes have in common.
const site = Class{
	category:     'pixnet'
	filename_fmt: '{num:>03}_{id}.{extension}'
	archive_fmt:  '{id}'
}

pub const classes = [
	Class{
		...site
		name:          'PixnetImageExtractor'
		subcategory:   'image'
		directory_fmt: ['{category}', '{blog}']
		filename_fmt:  '{id}.{extension}'
		pattern:       base_pattern + r'/album/photo/(\d+)'
		example:       'https://USER.pixnet.net/album/photo/12345'
		new:           fn () Site {
			return &Image{}
		}
	},
	Class{
		...site
		name:          'PixnetSetExtractor'
		subcategory:   'set'
		directory_fmt: ['{category}', '{blog}', '{folder_id} {folder_title}', '{set_id} {set_title}']
		pattern:       base_pattern + r'/album/set/(\d+)'
		example:       'https://USER.pixnet.net/album/set/12345'
		new:           fn () Site {
			return &Set{}
		}
	},
	Class{
		...site
		name:        'PixnetFolderExtractor'
		subcategory: 'folder'
		pattern:     base_pattern + r'/album/folder/(\d+)'
		example:     'https://USER.pixnet.net/album/folder/12345'
		new:         fn () Site {
			return &Folder{}
		}
	},
	Class{
		...site
		name:        'PixnetUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '()(?:/blog|/album(?:/list)?)?/?(?:\$|[?#])'
		example:     'https://USER.pixnet.net/'
		new:         fn () Site {
			return &User{}
		}
	},
]

// Pixnet is the base of the pixnet extractors.
struct Pixnet {
	extractor.Extractor
mut:
	blog    string
	item_id string
}

fn (mut x Pixnet) setup() ! {
	x.blog, x.item_id = x.group(0), x.group(1)
	x.root = 'https://${x.blog}.pixnet.net'
}

// queue_items sends the sets and folders of a page: upstream's items().
fn (mut x Pixnet) queue_items(url string) ! {
	page := x.request(url, encoding: 'utf-8')!.text()
	user, _, _ := text.rpartition(text.extr(page, '<meta name="author" content="', '";'), ' (')
	data := value.dict({
		'blog': v(x.blog)
		'user': v(user)
	})

	x.pagination(page, fn [mut x, data] (info string) ! {
		link, _ := text.extract_all(info, [['url', ' href="', '"'], ['alt', ' alt="', '"']])
		item_url := link.get('url').as_str('rpartition')!
		item := value.dict({
			'id':         v(text.parse_int(item_url.all_after_last('/')))
			'title':      v(unescape(link.get('alt'))!)
			'_extractor': v(if item_url.contains('/folder/') {
				'PixnetFolderExtractor'
			} else {
				'PixnetSetExtractor'
			})
		})
		item.update(data)
		x.yield_queue(item_url, item)!
	})!
}

fn (mut x Pixnet) pagination(first string, emit fn (string) !) ! {
	mut page := first
	for {
		for info in text.extract_iter(page, '<li id="', '</li>') {
			emit(info)!
		}

		// Upstream's error for an album with a password needs a `pnext` that is None, which it never
		// is: such an album is an empty one.
		pnext := text.extr(page, 'class="nextBtn"', '>')
		if !pnext.contains('href') {
			return
		}
		url := x.root + text.extr(pnext, 'href="', '"')
		page = x.request(url, encoding: 'utf-8')!.text()
	}
}

// unescape is text.unescape() for the result of extract().
fn unescape(x Value) !string {
	if x.is_none() {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}
	return text.unescape(x.str())
}

// Image is for a single photo from pixnet.net
struct Image {
	Pixnet
}

fn (mut x Image) items() ! {
	data := x.request_json('https://api.pixnet.cc/oembed',
		params: value.dict({
			'url':    v('https://${x.blog}.pixnet.net/album/photo/${x.item_id}')
			'format': v('json')
		})
	)!
	url := data.at('url')!.as_str('rpartition')!
	data.set('id', text.parse_int(url.all_after_last('/').all_before('-')))
	filename, _, extension := text.rpartition(data.at('title')!.as_str('rpartition')!, '.')
	data.set('filename', filename)
	data.set('extension', extension)
	data.set('blog', x.blog)
	data.set('user', data.at('author_name')!)
	data.delete('author_name')

	x.yield_directory(data)!
	x.yield_url(url, data)!
}

// Set is for images from a pixnet set
struct Set {
	Pixnet
mut:
	num int
}

fn (mut x Set) items() ! {
	page := x.request('${x.root}/album/set/${x.item_id}', encoding: 'utf-8')!.text()
	data := x.metadata(page)!

	x.yield_directory(data)!
	x.num = 0
	x.pagination(page, fn [mut x, data] (info string) ! {
		x.num++
		link, _ := text.extract_all(info, [['url', ' href="', '"'], ['src', ' src="', '"'],
			['alt', ' alt="', '"']])
		id := link.get('url').as_str('rpartition')!.all_after_last('/').all_before('#')
		src := link.get('src').as_str('replace')!
		url := src.replace('_s.', '.')

		photo := value.dict({
			'id':        v(text.parse_int(id))
			'url':       v(url)
			'num':       v(x.num)
			'filename':  link.get('alt')
			'extension': v(src.all_after_last('.'))
		})
		photo.update(data)
		x.yield_url(url, photo)!
	})!
}

fn (mut x Set) metadata(page string) !Value {
	data, _ := text.extract_all(page, [
		['user', '<meta name="author" content="', '";'],
		['', 'id="breadcrumb"', ''],
		['fid', '/folder/', '"'],
		['fname', '>', '<'],
		['sid', '/set/', '"'],
		['sname', '>', '<'],
	])
	user, _, _ := text.rpartition(data.get('user').as_str('rpartition')!, ' (')
	return value.dict({
		'blog':         v(x.blog)
		'user':         v(user)
		'folder_id':    if fid := text.parse_int_opt(data.get('fid')) { v(fid) } else { v('') }
		'folder_title': v(text.strip(unescape(data.get('fname'))!))
		'set_id':       v(text.parse_int(data.get('sid')))
		'set_title':    v(unescape(data.get('sname'))!)
	})
}

// Folder is for all sets in a pixnet folder
struct Folder {
	Pixnet
}

fn (mut x Folder) items() ! {
	x.queue_items('${x.root}/album/folder/${x.item_id}')!
}

// User is for all sets and folders of a pixnet user
struct User {
	Pixnet
}

fn (mut x User) items() ! {
	x.queue_items('${x.root}${x.item_id}/album/list')!
}
