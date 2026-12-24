// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.share-image.com/
module shareimage

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, dict, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'ShareimageGalleryExtractor'
		category: 'shareimage'
		root:     'https://www.share-image.com'
		pattern:  r'(?:https?://)?(?:www\.)?share-image\.com(/(\d+)[^/?#]*)'
		example:  'https://www.share-image.com/12345-TITLE'
		new:      fn () Site {
			return &ShareimageGallery{}
		}
	},
]

// ShareimageGallery extracts image galleries from share-image.com.
struct ShareimageGallery {
	extractor.GalleryExtractor
mut:
	schema Value
}

fn (mut x ShareimageGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x ShareimageGallery) metadata(page string) !Value {
	x.schema = x.extract_jsonld(page)!
	return dict({
		'gallery_id':  v(text.parse_int(x.group(1)))
		'gallery_url': x.schema.get('url')
		'title':       x.schema.get('name')
	})
}

fn (mut x ShareimageGallery) images(page string, emit Emit) ! {
	for url in x.schema.at('image')!.iter()! {
		emit(extractor.image(url.str()))!
	}
}
