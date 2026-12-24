// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://myhentaigallery.com/
module myhentaigallery

import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?myhentaigallery\.com'

// site is what the classes have in common.
const site = Class{
	category: 'myhentaigallery'
	root:     'https://myhentaigallery.com'
}

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'MyhentaigalleryGalleryExtractor'
		category:      'myhentaigallery'
		directory_fmt: ['{category}', '{gallery_id} {artist:?[/] /J, }{title}']
		root:          'https://myhentaigallery.com'
		pattern:       base_pattern + r'/(?:a|g(?:allery/(?:thumbnails|show))?)/(\d+)'
		example:       'https://myhentaigallery.com/a/12345'
		new:           fn () Site {
			return &MyhentaigalleryGallery{}
		}
	},
	Class{
		...site
		name:        'MyhentaigalleryTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'/[ag]/((artist|category|group|parody)/(\d+).*)'
		example:     'https://myhentaigallery.com/a/category/123'
		new:         fn () Site {
			return &MyhentaigalleryTag{}
		}
	},
]

// MyhentaigalleryGallery is for image galleries from myhentaigallery.com
struct MyhentaigalleryGallery {
	extractor.GalleryExtractor
mut:
	gallery_id string
}

fn (mut x MyhentaigalleryGallery) setup() ! {
	x.gallery_id = x.group(0)
	x.page_url = '${x.root}/g/${x.gallery_id}'
}

fn (mut x MyhentaigalleryGallery) init() ! {
	x.session.headers.set('Referer', x.page_url)
}

fn (mut x MyhentaigalleryGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x MyhentaigalleryGallery) metadata(page string) !Value {
	mut extr := text.extract_from(page)

	mut title := text.lstrip(extr.get('<div class="comic-description">\n', '</h1>'))
	if title.starts_with('<h1>') {
		title = title[4..]
	}

	if title == '' {
		return exception.not_found('gallery')
	}

	data := new_dict()
	data.set('title', text.unescape(title))
	data.set('gallery_id', text.parse_int(x.gallery_id))
	data.set('tags', text.split_html(extr.get('        Categories:', '</div>')))
	data.set('artist', text.split_html(extr.get('        Artists:', '</div>')))
	data.set('group', text.split_html(extr.get('        Groups:', '</div>')))
	data.set('parodies', text.split_html(extr.get('        Parodies:', '</div>')))
	return data
}

fn (mut x MyhentaigalleryGallery) images(page string, emit Emit) ! {
	for thumb in text.extract_iter(page, 'class="comic-thumb"', '</div>') {
		url := text.unescape(text.extr(thumb, 'src="', '"'))
		emit(extractor.image(url.replace('/thumbnail/', '/original/')))!
	}
}

// MyhentaigalleryTag is for myhentaigallery tag searches
struct MyhentaigalleryTag {
	extractor.Extractor
}

fn (mut x MyhentaigalleryTag) items() ! {
	data := v({
		'_extractor': 'MyhentaigalleryGalleryExtractor'
	})
	x.galleries(fn [mut x, data] (url Value) ! {
		x.yield_queue(url.str(), data)!
	})!
}

fn (mut x MyhentaigalleryTag) galleries(emit Emit) ! {
	root := x.root
	mut url := root + x.group(0)

	for {
		page := x.request(url)!.text()

		for inner in text.extract_iter(page, '<div class="comic-inner">', '<div') {
			emit(v(root + text.extr(inner, 'href="', '"')))!
		}

		pos := page.index('>Next<') or { return }
		url = root + text.rextr(page, 'href="', '"', pos: pos)
	}
}
