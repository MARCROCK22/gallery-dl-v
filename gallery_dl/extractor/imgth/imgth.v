// Copyright 2015-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imgth.com/
module imgth

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'ImgthGalleryExtractor'
		category: 'imgth'
		root:     'https://imgth.com'
		pattern:  r'(?:https?://)?(?:www\.)?imgth\.com/gallery/(\d+)'
		example:  'https://imgth.com/gallery/123/TITLE'
		new:      fn () Site {
			return &ImgthGallery{ images_lazy: true }
		}
	},
]

struct ImgthGallery {
	extractor.GalleryExtractor
mut:
	gallery_id string
}

fn (mut x ImgthGallery) setup() ! {
	x.gallery_id = x.group(0)
	x.page_url = '${x.root}/gallery/${x.gallery_id}/g/'
}

fn (mut x ImgthGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x ImgthGallery) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	return value.dict({
		'gallery_id': v(text.parse_int(x.gallery_id))
		'title':      v(text.unescape(extr.get('<h1>', '</h1>')))
		'count':      v(text.parse_int(extr.get('total of images in this gallery: ', ' ')))
		'date':       v(dt.parse(extr.get('created on ', ' by <').replace_once('th, ', ' ').replace_once('nd, ',
			' ').replace_once('st, ', ' '), '%B %d %Y at %H:%M'))
		'user':       v(text.unescape(extr.get('>', '<')))
	})
}

fn (mut x ImgthGallery) images(first string, emit Emit) ! {
	mut page := first
	mut pnum := 0

	for {
		thumbs := text.extr(page, '<ul class="thumbnails">', '</ul>')
		for url in text.extract_iter(thumbs, '<img src="', '"') {
			_, _, path := text.partition(url, '/thumbs/')
			emit(extractor.image('${x.root}/images/${path}'))!
		}

		if !page.contains('<li class="next">') {
			return
		}

		pnum++
		page = x.request('${x.root}/gallery/${x.gallery_id}/g/page/${pnum}')!.text()
	}
}
