// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hentai-cosplay-xxx.com/
// (also works for hentai-img-xxx.com and porn-image.com)
module hentaicosplays

import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const family = extractor.new_family('hentaicosplays', [
	Instance{
		category: 'hentaicosplay'
		root:     'https://hentai-cosplay-xxx.com'
		pattern:  r'(?:\w\w\.)?hentai-cosplays?(?:-xxx)?\.com'
	},
	Instance{
		category: 'hentaiimg'
		root:     'https://hentai-img-xxx.com'
		pattern:  r'(?:\w\w\.)?hentai-img(?:-xxx)?\.com'
	},
	Instance{
		category: 'pornimage'
		root:     'https://porn-image.com'
		pattern:  r'(?:\w\w\.)?porn-images?(?:-xxx)?\.com'
	},
])

pub const classes = [
	Class{
		name:          'HentaicosplaysGalleryExtractor'
		subcategory:   'gallery'
		basecategory:  'hentaicosplays'
		directory_fmt: ['{site}', '{title}']
		archive_fmt:   '{title}_{filename}'
		family:        family
		pattern:       r'/(?:image|story)/([\w-]+)'
		example:       'https://hentai-cosplay-xxx.com/image/TITLE/'
		new:           fn () Site {
			return &HentaicosplaysGallery{}
		}
	},
]

struct HentaicosplaysGallery {
	extractor.GalleryExtractor
mut:
	slug string
}

fn (mut x HentaicosplaysGallery) setup() ! {
	x.slug = x.group(-1)
	x.page_url = '${x.root}/story/${x.slug}/'
}

fn (mut x HentaicosplaysGallery) init() ! {
	x.session.headers.set('Referer', x.page_url)
}

fn (mut x HentaicosplaysGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x HentaicosplaysGallery) metadata(page string) !Value {
	title, _, _ := text.rpartition(text.extr(page, '<title>', '</title>'), ' Story Viewer - ')
	_, _, host := text.partition(x.root, '://')
	name, _, _ := text.rpartition(host, '.')
	return value.dict({
		'title': v(text.unescape(title))
		'slug':  v(x.slug)
		'site':  v(name)
	})
}

fn (mut x HentaicosplaysGallery) images(page string, emit Emit) ! {
	for url in text.extract_iter(page, '<amp-img class="auto-style" src="', '"') {
		emit(extractor.image(url.replace_once('http:', 'https:')))!
	}
}
