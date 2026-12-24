// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://bbc.co.uk/
module bbc

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?bbc\.co\.uk(/programmes/'

// site is what the classes have in common.
const site = Class{
	category: 'bbc'
	root:     'https://www.bbc.co.uk'
}

pub const classes = [
	Class{
		...site
		name:          'BbcGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{path:I}']
		filename_fmt:  '{num:>02}.{extension}'
		archive_fmt:   '{programme}_{num}'
		pattern:       base_pattern + '[^/?#]+(?!/galleries)(?:/[^/?#]+)?)\$'
		example:       'https://www.bbc.co.uk/programmes/PATH'
		new:           fn () Site {
			return &Gallery{}
		}
	},
	Class{
		...site
		name:        'BbcProgrammeExtractor'
		subcategory: 'programme'
		pattern:     base_pattern + r'[^/?#]+/galleries)(?:/?\?page=(\d+))?'
		example:     'https://www.bbc.co.uk/programmes/ID/galleries'
		new:         fn () Site {
			return &Programme{}
		}
	},
]

// Gallery is for a programme gallery on bbc.co.uk
struct Gallery {
	extractor.GalleryExtractor
}

fn (mut x Gallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Gallery) metadata(page string) !Value {
	data := x.extract_jsonld(page)!

	mut names := []string{}
	res := new_dict()
	res.set('title', text.unescape(text.extr(page, '<h1>', '</h1>').all_after_last('</span>')))
	res.set('description', text.unescape(text.extr(page, 'property="og:description" content="', '"')))
	res.set('programme', x.page_url.split('/')[4])
	for element in data.at('itemListElement')!.iter()! {
		names << element.at('name')!.str()
	}
	res.set('path', util.unique_sequence(names))
	return res
}

fn (mut x Gallery) images(page string, emit Emit) ! {
	mut width := x.config('width').int()
	width = if width != 0 { width - width % 16 } else { 1920 }
	dimensions := '/${width}xn/'

	for img in text.extract_iter(page, 'class="gallery__thumbnail', '>') {
		src := text.extr(img, 'data-image-src="', '"')
		emit(extractor.image(src.replace('/320x180_b/', dimensions), value.dict({
			'title_image': v(text.unescape(text.extr(img, 'data-gallery-title="', '"')))
			'synopsis':    v(text.unescape(text.extr(img, 'data-gallery-synopsis="', '"')))
			'_fallback':   v(fallback_urls(src, width))
		})))!
	}
}

fn fallback_urls(src string, max_width i64) []string {
	front, _, back := text.partition(src, '/320x180_b/')
	mut urls := []string{}
	for width in [1920, 1600, 1280, 976] {
		if width < max_width {
			urls << '${front}/${width}xn/${back}'
		}
	}
	return urls
}

// Programme is for all galleries of a bbc programme
struct Programme {
	extractor.Extractor
}

fn (mut x Programme) items() ! {
	data := value.dict({
		'_extractor': v('BbcGalleryExtractor')
	})
	params := value.dict({
		'page': v(text.parse_int(x.group(1), 1))
	})
	galleries_url := x.root + x.group(0)

	for {
		page := x.request(galleries_url, params: params)!.text()
		for programme_id in text.extract_iter(page, '<a href="https://www.bbc.co.uk/programmes/',
			'"') {
			x.yield_queue('https://www.bbc.co.uk/programmes/' + programme_id, data)!
		}
		if !page.contains('rel="next"') {
			return
		}
		params.set('page', params.get('page').int() + 1)
	}
}
