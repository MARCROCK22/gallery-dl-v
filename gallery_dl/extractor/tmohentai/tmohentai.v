// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tmohentai.com/
module tmohentai

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'TmohentaiGalleryExtractor'
		category:      'tmohentai'
		directory_fmt: ['{category}', '{title} ({gallery_id})']
		root:          'http://tmohentai.com'
		pattern:       r'(?:https?://)?tmohentai\.com/(?:contents|reader)/(\w+)'
		example:       'https://tmohentai.com/contents/12345a67b89c0'
		new:           fn () Site {
			return &TmohentaiGallery{}
		}
	},
]

struct TmohentaiGallery {
	extractor.GalleryExtractor
mut:
	gallery_id string
}

fn (mut x TmohentaiGallery) setup() ! {
	x.gallery_id = x.group(0)
	x.page_url = '${x.root}/contents/${x.gallery_id}'
}

fn (mut x TmohentaiGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x TmohentaiGallery) images(page string, emit Emit) ! {
	base := 'https://imgrojo.tmohentai.com/contents/${x.gallery_id}/'
	cnt := page.count('class="lanzador')
	for i in 0 .. cnt {
		emit(extractor.image('${base}${i:03}.webp'))!
	}
}

fn (mut x TmohentaiGallery) metadata(page string) !Value {
	mut extr := text.extract_from(page)

	return value.dict({
		'gallery_id': v(x.gallery_id)
		'title':      v(text.unescape(text.strip(extr.get('<h3>', '<'))))
		'artists':    v(text.split_html(extr.get('<label>Artists and Artists Groups</label>', '</ul>')))
		'genres':     v(text.split_html(extr.get('<label>Genders</label>', '</ul>')))
		'tags':       v(text.split_html(extr.get('<label>Tags</label>', '</ul>')))
		'uploader':   v(text.remove_html(extr.get('<label>Uploaded By</label>', '</ul>')))
		'language':   v(extr.get('&nbsp;', '\n'))
	})
}
