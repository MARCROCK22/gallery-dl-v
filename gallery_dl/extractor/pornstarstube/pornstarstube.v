// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://pornstars.tube/
module pornstarstube

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'PornstarstubeGalleryExtractor'
		category: 'pornstarstube'
		root:     'https://pornstars.tube'
		pattern:  r'(?:https?://)?(?:www\.)?pornstars\.tube/albums/(\d+)(?:/([\w-]+))?'
		example:  'https://pornstars.tube/albums/12345/SLUG/'
		new:      fn () Site {
			return &Gallery{}
		}
	},
]

// Gallery is for image galleries from pornstars.tube
struct Gallery {
	extractor.GalleryExtractor
}

fn (mut x Gallery) setup() ! {
	slug := if x.group(1) != '' { x.group(1) } else { 'a' }
	x.page_url = '${x.root}/albums/${x.group(0)}/${slug}/'
}

fn (mut x Gallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Gallery) metadata(page string) !Value {
	gid, slug := x.group(0), x.group(1)
	return value.dict({
		'gallery_id':  v(text.parse_int(gid))
		'slug':        v(slug)
		'title':       v(text.unescape(text.extr(page, '<title>', ' - PORNSTARS.TUBE</title>')))
		'description': v(text.unescape(text.extr(page, 'name="description" content="', '"')))
		'tags':        v(text.extr(page, 'name="keywords" content="', '"').split(', '))
	})
}

fn (mut x Gallery) images(page string, emit Emit) ! {
	album := text.extr(page, 'class="block-album"', '\n</div>')
	for url in text.extract_iter(album, ' href="', '"') {
		emit(extractor.image(url))!
	}
}
