// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://ok.porn/
module okporn

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'OkpornGalleryExtractor'
		category: 'okporn'
		root:     'https://ok.porn'
		pattern:  r'(?:https?://)?(?:www\.)?ok\.porn/albums/(\d+)'
		example:  'https://ok.porn/albums/12345/'
		new:      fn () Site {
			return &Gallery{}
		}
	},
]

// Gallery is for image galleries from ok.porn
struct Gallery {
	extractor.GalleryExtractor
}

fn (mut x Gallery) setup() ! {
	x.page_url = '${x.root}/albums/${x.group(0)}/'
}

fn (mut x Gallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Gallery) metadata(page string) !Value {
	return value.dict({
		'gallery_id':  v(text.parse_int(x.group(0)))
		'title':       v(text.unescape(text.extr(page, 'h1 class=title>', '</h1>')))
		'description': v(text.unescape(text.extr(page, 'name="description" content="', '"')))
		'tags':        v(text.extr(page, 'name="keywords" content="', '"').split(', '))
	})
}

fn (mut x Gallery) images(page string, emit Emit) ! {
	for url in text.extract_iter(page, 'data-original="', '"') {
		emit(extractor.image(url))!
	}
}
