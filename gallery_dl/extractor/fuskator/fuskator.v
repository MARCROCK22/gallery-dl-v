// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fuskator.com/
module fuskator

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

// site is what the classes have in common.
const site = Class{
	category: 'fuskator'
	root:     'https://fuskator.com'
}

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'FuskatorGalleryExtractor'
		category: 'fuskator'
		root:     'https://fuskator.com'
		pattern:  r'(?:https?://)?fuskator\.com/(?:thumbs|expanded)/([^/?#]+)'
		example:  'https://fuskator.com/thumbs/ID/'
		new:      fn () Site {
			return &Gallery{}
		}
	},
	Class{
		...site
		name:        'FuskatorSearchExtractor'
		subcategory: 'search'
		pattern:     r'(?:https?://)?fuskator\.com(/(?:search|page)/.+)'
		example:     'https://fuskator.com/search/TAG/'
		new:         fn () Site {
			return &Search{}
		}
	},
]

// Gallery is for image galleries on fuskator.com
struct Gallery {
	extractor.GalleryExtractor
mut:
	gallery_hash string
	data         Value
}

fn (mut x Gallery) setup() ! {
	x.gallery_hash = x.group(0)
	x.page_url = '${x.root}/thumbs/${x.gallery_hash}/index.html'
}

fn (mut x Gallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Gallery) metadata(page string) !Value {
	headers := {
		'Referer':          x.page_url
		'X-Requested-With': 'XMLHttpRequest'
	}
	auth := x.request(x.root + '/ajax/auth.aspx', method: 'POST', headers: headers)!.text()

	params := value.dict({
		'X-Auth': v(auth)
		'hash':   v(x.gallery_hash)
		'_':      v(i64(dt.time()))
	})
	x.data = x.request_json(x.root + '/ajax/gal.aspx', params: params, headers: headers)!

	title, _, gallery_id := text.rpartition(text.strip(text.extr(page, '<title>', '</title>')), '#')

	data := new_dict()
	data.set('gallery_id', text.parse_int(gallery_id))
	data.set('gallery_hash', x.gallery_hash)
	data.set('title', text.unescape(value.slice(title, 0, -15)))
	data.set('views', x.data.get('hits'))
	data.set('score', x.data.get('rating'))
	data.set('tags', x.data.get('tags').or_(v('')).as_str('split')!.split(','))
	return data
}

fn (mut x Gallery) images(page string, emit Emit) ! {
	for image in x.data.at('images')!.iter()! {
		emit(extractor.image('https:' + image.at('imageUrl')!.to_str()!, image))!
	}
}

// Search is for search results on fuskator.com
struct Search {
	extractor.Extractor
}

fn (mut x Search) items() ! {
	mut url := x.root + x.group(0)
	data := value.dict({
		'_extractor': v('FuskatorGalleryExtractor')
	})

	for {
		page := x.request(url)!.text()
		for path in text.extract_iter(page, 'class="pic_pad"><a href="', '"') {
			x.yield_queue(x.root + path, data)!
		}

		pages := text.extr(page, 'class="pages"><span>', '>&gt;&gt;<')
		if pages == '' {
			return
		}
		url = x.root + text.rextr(pages, 'href="', '"')
	}
}
