// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.imagebam.com/
module imagebam

import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, v }

// site is what the classes have in common.
const site = Class{
	category: 'imagebam'
	root:     'https://www.imagebam.com'
}

pub const classes = [
	Class{
		...site
		name:          'ImagebamGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{title} {gallery_key}']
		filename_fmt:  '{num:>03} {filename}.{extension}'
		archive_fmt:   '{gallery_key}_{image_key}'
		pattern:       r'(?:https?://)?(?:www\.)?imagebam\.com(/(?:gallery/|view/G)[a-zA-Z0-9]+)'
		example:       'https://www.imagebam.com/view/GID'
		new:           fn () Site {
			return &ImagebamGallery{}
		}
	},
	Class{
		...site
		name:        'ImagebamImageExtractor'
		subcategory: 'image'
		archive_fmt: '{image_key}'
		pattern:     r'(?:https?://)?(?:\w+\.)?imagebam\.com(/(?:image/|view/M|(?:[0-9a-f]{2}/){3})[a-zA-Z0-9]+)'
		example:     'https://www.imagebam.com/view/MID'
		new:         fn () Site {
			return &ImagebamImage{}
		}
	},
]

// Imagebam is the base of the imagebam extractors.
struct Imagebam {
	extractor.Extractor
mut:
	path string
}

fn (mut x Imagebam) setup() ! {
	x.path = x.group(0)
}

fn (mut x Imagebam) init() ! {
	x.cookies.set('nsfw_inter', '1', 'www.imagebam.com')
	x.cookies.set('sfw_inter', '1', 'www.imagebam.com')
}

fn (mut x Imagebam) parse_image_page(path string) !Value {
	page := x.request(x.root + path)!.text()
	url, pos := text.extract(page, '<img src="https://images', '"')
	if url == '' {
		return exception.not_found('image')
	}
	filename, end := text.extract(page, 'alt="', '"', pos)
	if end == pos {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}

	return text.nameext_from_name(text.unescape(filename), value.dict({
		'url':       v('https://images' + url)
		'image_key': v(path.all_after_last('/'))
	}))
}

struct ImagebamGallery {
	Imagebam
}

fn (mut x ImagebamGallery) items() ! {
	page := x.request(x.root + x.path, notfound: x.cls.subcategory)!.text()

	images := x.images(page)!.reverse()

	data := x.metadata(page)
	data.set('count', images.len)
	data.set('gallery_key', x.path.all_after_last('/'))

	x.yield_directory(data)!
	for i, path in images {
		data.set('num', i + 1)
		image := x.parse_image_page(path)!
		image.update(data)
		x.yield_url(image.get('url').str(), image)!
	}
}

fn (x &ImagebamGallery) metadata(page string) Value {
	return value.dict({
		'title': v(text.unescape(text.strip(text.extr(page, 'id="gallery-name">', '<'))))
	})
}

fn (mut x ImagebamGallery) images(first string) ![]string {
	find := re.re(r'<a href="https://www\.imagebam\.com(/(?:image/|view/M)[a-zA-Z0-9]+)')
	mut page := first
	mut paths := []string{}
	for {
		paths << find.findall(page)
		pos := page.index('rel="next" aria-label="Next') or { -1 }
		if pos > 0 {
			url := text.rextr(page, 'href="', '"', pos: pos)
			if url != '' {
				page = x.request(url)!.text()
				continue
			}
		}
		break
	}
	return paths
}

struct ImagebamImage {
	Imagebam
}

fn (mut x ImagebamImage) items() ! {
	mut path := x.path
	if path[3] == `/` {
		path = if path[10] == `M` { '/view/' } else { '/image/' } + path[10..]
	}

	image := x.parse_image_page(path)!
	x.yield_directory(image)!
	x.yield_url(image.get('url').str(), image)!
}
