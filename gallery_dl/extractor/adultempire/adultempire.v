// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.adultempire.com/
module adultempire

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'AdultempireGalleryExtractor'
		category: 'adultempire'
		root:     'https://www.adultempire.com'
		pattern:  r'(?:https?://)?(?:www\.)?adult(?:dvd)?empire\.com(/(\d+)/gallery\.html)'
		example:  'https://www.adultempire.com/12345/gallery.html'
		new:      fn () Site {
			return &Gallery{
				images_lazy: true
			}
		}
	},
]

// Gallery is for image galleries from www.adultempire.com
struct Gallery {
	extractor.GalleryExtractor
mut:
	gallery_id string
}

fn (mut x Gallery) setup() ! {
	x.GalleryExtractor.setup()!
	x.gallery_id = x.group(1)
}

fn (mut x Gallery) init() ! {
	x.cookies.set('ageConfirmed', 'true', 'www.adultempire.com')
}

fn (mut x Gallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Gallery) metadata(page string) !Value {
	pos := page.index('<div id="content">') or {
		return value.new_error('ValueError', 'substring not found')
	}
	mut extr := text.extract_from(page, pos: pos)

	data := new_dict()
	data.set('gallery_id', text.parse_int(x.gallery_id))
	data.set('title', text.unescape(extr.get('title="', '"')))
	data.set('studio', text.strip(extr.get('>studio</small>', '<')))
	data.set('date', dt.parse(text.strip(extr.get('>released</small>', '<')), '%m/%d/%Y'))
	mut actors := text.split_html(extr.get('<ul class="item-details item-cast-list ', '</ul>'))#[1..].clone()
	actors.sort()
	data.set('actors', actors)
	return data
}

fn (mut x Gallery) images(first_page string, emit Emit) ! {
	mut page := first_page
	params := value.dict({
		'page': value.v(1)
	})
	for {
		urls := text.extract_iter(page, 'rel="L"><img src="', '"')
		for url in urls {
			emit(extractor.image(url.replace('_200.', '_9600.')))!
		}
		if urls.len < 24 {
			return
		}
		params.set('page', params.get('page').int() + 1)
		page = x.request(x.page_url, params: params)!.text()
	}
}
