// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imageshack.com/
module imageshack

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?imageshack\.com'

// site is what the classes have in common.
const site = Class{
	category:      'imageshack'
	directory_fmt: ['{category}', '{owner[username]}']
	filename_fmt:  '{date:%Y-%m-%d} {id}{title:? - //[:230]}.{extension}'
	archive_fmt:   '{id}'
	root:          'https://imageshack.com'
}

pub const classes = [
	Class{
		...site
		name:        'ImageshackImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + '/i/([^/?#]+)'
		example:     'https://imageshack.com/i/ID'
		new:         fn () Site {
			return &ImageshackImage{}
		}
	},
	Class{
		...site
		name:          'ImageshackGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{owner[username]}', '{gallery[title]} ({gallery[id]})']
		archive_fmt:   '{gallery[id]}/{id}'
		pattern:       base_pattern + '/a/([^/?#]+)'
		example:       'https://imageshack.com/a/ID'
		new:           fn () Site {
			return &ImageshackGallery{}
		}
	},
	Class{
		...site
		name:        'ImageshackUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/user/([^/?#]+)'
		example:     'https://imageshack.com/user/USER'
		new:         fn () Site {
			return &ImageshackUser{}
		}
	},
]

// Imageshack is the base of the imageshack extractors.
struct Imageshack {
	extractor.Extractor
mut:
	offset int
}

// ImageshackSite is a site whose items() is image_items().
interface ImageshackSite {
	Site
mut:
	// images emits the images as the API describes them.
	images(emit Emit) !
}

// image_items is upstream's ImageshackExtractor.items().
fn image_items(mut s ImageshackSite) ! {
	mut x := s.base()
	s.images(fn [mut x] (img Value) ! {
		img.set('date', dt.parse_ts(img.at('creation_date')!))
		url := text.ensure_http_scheme(img.at('direct_link')!.s)

		name := img.at('original_filename')!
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

fn (mut x Imageshack) request_api(endpoint string, params Value) !Value {
	url := '${x.root}/rest_api/${endpoint}'
	params.set('ts', i64(dt.time()))
	headers := {
		'Accept':           'application/json, text/javascript, */*; q=0.01'
		'Content-Type':     'application/json'
		'X-Requested-With': 'XMLHttpRequest'
		'Sec-Fetch-Dest':   'empty'
		'Sec-Fetch-Mode':   'cors'
		'Sec-Fetch-Site':   'same-origin'
		'Priority':         'u=0'
	}
	return x.request_json(url, params: params, headers: headers)!.at('result')!
}

fn no_callback(data Value) {}

fn (mut x Imageshack) pagination(endpoint string, params Value, callback fn (data Value), emit Emit) ! {
	mut first := true
	for {
		data := x.request_api(endpoint, params)!

		if first {
			callback(data)
			first = false
		}
		total := data.get('total')
		x.kwdict.set('total', total)

		for img in data.at('images')!.iter()! {
			emit(img)!
		}

		if at_end(data, total) or {
			x.log.traceback(err)
			break
		} {
			break
		}
		params.set('offset', params.get('offset').int() + params.get('limit').int())
	}
}

fn at_end(data Value, total Value) !bool {
	return data.at('offset')!.compare(total)! >= 0
}

fn (mut x Imageshack) skip_posts(num int) !int {
	x.offset += num
	return num
}

fn (mut x Imageshack) skip_files(num int) !int {
	return x.skip_posts(num)!
}

struct ImageshackImage {
	Imageshack
}

fn (mut x ImageshackImage) items() ! {
	image_items(mut x)!
}

fn (mut x ImageshackImage) images(emit Emit) ! {
	img := x.request_api('/v2/images/' + x.group(0), value.new_dict())!
	emit(img)!
}

// upstream: skip_files = skip_posts = None
fn (mut x ImageshackImage) skip_posts(num int) !int {
	return 0
}

fn (mut x ImageshackImage) skip_files(num int) !int {
	return 0
}

struct ImageshackGallery {
	Imageshack
}

fn (mut x ImageshackGallery) items() ! {
	image_items(mut x)!
}

fn (mut x ImageshackGallery) images(emit Emit) ! {
	x.pagination('/v2/albums/' + x.group(0), value.dict({
		'limit':        v(40)
		'offset':       v(x.offset)
		'hide_empty':   v('true')
		'show_private': v('false')
	}), fn [mut x] (data Value) {
		x.parse_gallery(data)
	}, emit)!
}

fn (mut x ImageshackGallery) parse_gallery(data Value) {
	x.kwdict.set('gallery', value.dict({
		'id':          data.get('id')
		'title':       data.get('title')
		'description': data.get('description')
		'owner':       data.get('owner')
		'date':        v(dt.parse_ts(data.get('creation_date')))
	}))
}

struct ImageshackUser {
	Imageshack
}

fn (mut x ImageshackUser) items() ! {
	image_items(mut x)!
}

fn (mut x ImageshackUser) images(emit Emit) ! {
	x.pagination('/v2/images', value.dict({
		'username':   v(x.group(0))
		'limit':      v(40)
		'offset':     v(x.offset)
		'hide_empty': v('true')
	}), no_callback, emit)!
}
