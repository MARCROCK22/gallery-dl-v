// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://urlgalleries.com/
module urlgalleries

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:             'UrlgalleriesGalleryExtractor'
		category:         'urlgalleries'
		parent:           true
		root:             'https://urlgalleries.com'
		request_interval: '0.5-1.5'
		pattern:          r'(?:https?://)?(?:\w+\.)?urlgalleries\.com/([^/?#]+)/(\d+)(/[^/?#]+)?'
		example:          'https://urlgalleries.com/BLOG/12345/TITLE'
		new:              fn () Site {
			return &UrlgalleriesGallery{}
		}
	},
]

struct UrlgalleriesGallery {
	extractor.GalleryExtractor
mut:
	gallery_id string
}

fn (mut x UrlgalleriesGallery) items() ! {
	blog, slug := x.group(0), x.group(2)
	x.gallery_id = x.group(1)
	url := '${x.root}/${blog}/${x.gallery_id}${slug}/?a=10000'
	page := x.request(url)!.text()

	imgs := x.images(page)
	data := x.metadata(page)
	data.set('count', imgs.len)

	desc := data.pop('_desc').str()
	if desc.contains('. Published by ') {
		data.set('blog', text.extr(desc, '. Published by ', '.'))
	}

	x.yield_directory(data)!
	for i, img in imgs {
		data.set('num', i + 1)
		img_page := x.request(x.root + img)!.text()
		img_url := text.extr(img_page, ' IMAGE_URL = "', '"')
		x.yield_queue(img_url, data)!
	}
}

fn (x &UrlgalleriesGallery) metadata(page string) Value {
	mut extr := text.extract_from(page)
	return value.dict({
		'gallery_id': v(x.gallery_id)
		'_desc':      v(extr.get('property="og:description" content="', '"'))
		'date':       v(dt.parse_iso(extr.get('"datePublished":"', '"')))
		'blog':       v(text.unescape(extr.get('"@type":"ListItem","position":2,"name":"', '"')))
		'title':      v(text.unescape(text.strip(extr.get('"@type":"ListItem","position":3,"name":"', '"'))))
		'tags':       v(text.split_html(extr.get('<div class="badgeCatsInner"', '</div>'))#[1..])
	})
}

fn (x &UrlgalleriesGallery) images(page string) []string {
	imgs := text.extr(page, '<section ', '</section>')
	return text.extract_iter(imgs, ' href="', '"')
}
