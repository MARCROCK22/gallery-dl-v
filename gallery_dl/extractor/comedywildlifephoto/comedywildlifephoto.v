// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.comedywildlifephoto.com/
module comedywildlifephoto

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'ComedywildlifephotoGalleryExtractor'
		category:      'comedywildlifephoto'
		directory_fmt: ['{category}', '{section}', '{title}']
		filename_fmt:  '{num:>03} {filename}.{extension}'
		archive_fmt:   '{section}/{title}/{num}'
		root:          'https://www.comedywildlifephoto.com'
		pattern:       r'(?:https?://)?(?:www\.)?comedywildlifephoto\.com(/gallery/[^/?#]+/[^/?#]+\.php)'
		example:       'https://www.comedywildlifephoto.com/gallery/SECTION/TITLE.php'
		new:           fn () Site {
			return &Gallery{}
		}
	},
]

// Gallery is for comedywildlifephoto galleries
struct Gallery {
	extractor.GalleryExtractor
}

fn (mut x Gallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Gallery) metadata(page string) !Value {
	mut extr := text.extract_from(page)

	data := new_dict()
	data.set('section', text.strip(extr.get('<h1>', '<')))
	data.set('title', extr.get('>', '<'))
	data.set('description', text.unescape(extr.get('class="c1 np">', '<div')))
	return data
}

fn (mut x Gallery) images(page string, emit Emit) ! {
	for fig in text.extract_iter(page, '<figure', '</figure>') {
		width, _, height := text.partition(text.extr(fig, 'data-size="', '"'), 'x')
		emit(extractor.image(x.root + text.extr(fig, 'href="', '"'), value.dict({
			'width':   v(text.parse_int(width))
			'height':  v(text.parse_int(height))
			'caption': v(text.unescape(text.extr(fig, '<figcaption>', '<')))
		})))!
	}
}
