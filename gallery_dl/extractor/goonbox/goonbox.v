// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://goonbox.cr/
module goonbox

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?goonbox\.cr'

// site is what the classes have in common.
const site = Class{
	category:      'goonbox'
	directory_fmt: ['{category}', "{album[title]|''}{album[encoded_id]:? (/)/}"]
	filename_fmt:  '{num:?/ />03}{filename} ({encoded_id}).{extension}'
	archive_fmt:   '{encoded_id}'
	root:          'https://goonbox.cr'
}

pub const classes = [
	Class{
		...site
		name:        'GoonboxImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + '/img/([^/?#]+)'
		example:     'https://goonbox.cr/img/ID'
		new:         fn () Site {
			return &GoonboxImage{}
		}
	},
	Class{
		...site
		name:        'GoonboxAlbumExtractor'
		subcategory: 'album'
		pattern:     base_pattern + '/a/([^/?#]+)'
		example:     'https://goonbox.cr/a/ID'
		new:         fn () Site {
			return &GoonboxAlbum{}
		}
	},
	Class{
		...site
		name:          'GoonboxUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user[username]}']
		pattern:       base_pattern + '/u/([^/?#]+)'
		example:       'https://goonbox.cr/u/USER'
		new:           fn () Site {
			return &GoonboxUser{}
		}
	},
]

// GoonboxSite is a site whose items() is goonbox_items().
interface GoonboxSite {
	Site
mut:
	// images emits the images.
	images(emit Emit) !
}

struct Goonbox {
	extractor.Extractor
}

// goonbox_items is GoonboxExtractor.items().
fn goonbox_items(mut s GoonboxSite) ! {
	mut x := s.base()
	s.images(fn [mut x] (img Value) ! {
		original_url := img.at('original_url') or { return }
		url := original_url.str()

		img.set('date', dt.parse_iso(img.get('created_at')))
		img.set('date_updated', dt.parse_iso(img.get('updated_at')))

		name := img.get('original_filename')
		if name.truthy() {
			text.nameext_from_name(name.str(), img)
			if !img.get('extension').truthy() {
				img.set('extension', text.ext_from_url(url))
			}
		} else {
			text.nameext_from_url(url, img)
		}

		x.yield_directory(img)!
		x.yield_url(url, img)!
	})!
}

struct GoonboxImage {
	Goonbox
}

fn (mut x GoonboxImage) items() ! {
	goonbox_items(mut x)!
}

fn (mut x GoonboxImage) images(emit Emit) ! {
	mut data := x.request_json('${x.root}/api/images/${x.group(0).all_after_last('.')}')!

	if data.has('redirect') {
		data = x.request_json(data.at('redirect')!.str())!
	}

	img := data.at('image')!
	img.set('count', 1)
	img.set('user', data.get('uploader'))
	img.set('num', 0)

	if data.has('album_nav') {
		if num := album_num(data.at('album_nav')!) {
			img.set('num', num)
		} else {
			x.log.traceback(err)
		}
	}

	emit(img)!
}

fn album_num(nav Value) !i64 {
	return nav.at('total')!.to_int()!.int() - nav.at('position')!.to_int()!.int() + 1
}

struct GoonboxAlbum {
	Goonbox
}

fn (mut x GoonboxAlbum) items() ! {
	goonbox_items(mut x)!
}

fn (mut x GoonboxAlbum) images(emit Emit) ! {
	mut url := '${x.root}/api/albums/${x.group(0).all_after_last('.')}'
	mut params := value.none_
	mut num := v(0)

	for {
		data := x.request_json(url, params: params)!

		if data.has('redirect') {
			url = data.at('redirect')!.str()
			continue
		}
		if data.has('album') {
			album := data.at('album')!
			x.kwdict.set('album', album)
			num = album.get('images_count')
			x.kwdict.set('count', num)
		}

		num = emit_images(data.at('images')!, num, emit)!

		pgn := data.at('pagination') or { break }
		current_page := pgn.at('current_page') or { break }
		last_page := pgn.at('last_page') or { break }
		if current_page == last_page {
			break
		}

		if params.is_none() {
			url += '/images'
			params = dict({
				'page': v(2)
			})
		} else {
			params.set('page', params.get('page').int() + 1)
		}
	}
}

// emit_images emits images with their numbers, which count down from `num`, and returns the next one.
fn emit_images(images Value, num Value, emit Emit) !Value {
	mut n := num
	for img in images.iter()! {
		img.set('num', n)
		if n.is_none() {
			return value.new_error('TypeError', "unsupported operand type(s) for -=: 'NoneType' and 'int'")
		}
		n = v(n.int() - 1)
		emit(img)!
	}
	return n
}

struct GoonboxUser {
	Goonbox
}

fn (mut x GoonboxUser) items() ! {
	goonbox_items(mut x)!
}

fn (mut x GoonboxUser) images(emit Emit) ! {
	mut url := '${x.root}/api/users/${x.group(0)}'
	x.kwdict.set('user', x.request_json(url)!.at('user')!)

	url += '/images'
	params := dict({
		'page':     v(1)
		'per_page': v(100)
	})
	mut num := value.none_

	for {
		data := x.request_json(url, params: params)!
		pgn := data.at('pagination')!

		if num.is_none() {
			num = pgn.at('total')!
			x.kwdict.set('count', num)
		}

		num = emit_images(data.at('images')!, num, emit)!

		if pgn.at('current_page')!.compare(pgn.at('last_page')!)! >= 0 {
			break
		}
		params.set('page', params.get('page').int() + 1)
	}
}
