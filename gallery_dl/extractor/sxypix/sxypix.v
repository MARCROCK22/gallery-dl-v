// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://sxypix.com/
module sxypix

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'SxypixGalleryExtractor'
		category: 'sxypix'
		root:     'https://sxypix.com'
		pattern:  r'(?:https?://)?(?:www\.)?sxypix\.com(/w/(\w+))'
		example:  'https://sxypix.com/w/2bbaf1b24a5863d0e73436619bbaa7ee'
		new:      fn () Site {
			return &SxypixGallery{}
		}
	},
]

// SxypixGallery is for image galleries from sxypix.com.
struct SxypixGallery {
	extractor.GalleryExtractor
}

fn (mut x SxypixGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x SxypixGallery) metadata(page string) !Value {
	return v({
		'gallery_id': x.group(1)
		'title':      text.unescape(text.extr(page, '<meta name="keywords" content="', '"'))
	})
}

fn (mut x SxypixGallery) images(page string, emit Emit) ! {
	data := v({
		'aid':   text.extr(page, "data-aid='", "'")
		'ghash': text.extr(page, "data-ghash='", "'")
	})
	gallery := x.request_json('https://sxypix.com/php/gall.php', method: 'POST', data: data)!

	base := 'https://x.'
	for entry in gallery.at('r')!.iter()! {
		emit(extractor.image(base + text.extr(entry.str(), "data-src='//.", "'")))!
	}
}
