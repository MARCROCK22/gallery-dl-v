// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hentaidad.com/
module hentaidad

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?hentaidad\.com'

// site is what the classes have in common.
const site = Class{
	category: 'hentaidad'
	root:     'https://hentaidad.com'
}

pub const classes = [
	Class{
		...site
		name:          'HentaidadGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{gallery_id:?/ /}{title}']
		filename_fmt:  '{num:>04}.{extension}'
		archive_fmt:   '{gallery_id|slug}_{num}'
		pattern:       base_pattern + r'(/(?!search\b|hentai/)[\w-]*)'
		example:       'https://hentaidad.com/SLUG-12345'
		new:           fn () Site {
			return &HentaidadGallery{}
		}
	},
	Class{
		...site
		name:        'HentaidadSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search/?\?([^#]+)'
		example:     'https://hentaidad.com/search?q=QUERY'
		new:         fn () Site {
			return &HentaidadSearch{}
		}
	},
	Class{
		...site
		name:        'HentaidadTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '/hentai/(.+)'
		example:     'https://hentaidad.com/hentai/TAG'
		new:         fn () Site {
			return &HentaidadTag{}
		}
	},
]

struct Hentaidad {
	extractor.Extractor
}

// send_galleries is HentaidadExtractor.items() and _pagination().
fn (mut x Hentaidad) send_galleries(first_url string) ! {
	data := v({
		'_extractor': 'HentaidadGalleryExtractor'
	})
	base := x.root

	mut url := first_url
	for {
		page := x.request(url)!.text()

		for path in text.extract_iter(page, 'class="archive-card-link" href="', '"') {
			x.yield_queue(base + path, data)!
		}

		next := text.extr(page, ' rel="next" href="', '"')
		if next == '' {
			break
		}
		url = text.urljoin(x.root, text.unescape(next))
	}
}

struct HentaidadGallery {
	extractor.GalleryExtractor
mut:
	image Value
}

fn (mut x HentaidadGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x HentaidadGallery) metadata(page string) !Value {
	graph := x.extract_jsonld(page)!.at('@graph')!
	web := graph.idx(0)!
	gal := graph.idx(-1)!
	img := gal.at('image')!
	x.image = img

	name := web.at('name')!.as_str('endswith')!.trim_string_right(' | Hentaidad')
	slug := web.at('url')!.as_str('rfind')!.all_after_last('/')
	gid := v(slug.all_after_last('-')).to_int() or { v(0) }

	return value.dict({
		'gallery_id':  gid
		'slug':        v(slug)
		'title':       v(name)
		'description': web.at('description')!
		'lang':        web.at('inLanguage')!
		'date':        v(dt.parse_iso(gal.at('datePublished')!))
		'cover':       pop_first(img)!
	})
}

// pop_first is image.pop(0), which fails for a single image that is not in a list.
fn pop_first(image Value) !Value {
	if image.is_dict() {
		return value.new_error('KeyError', '0')
	}
	if !image.is_list() {
		return value.new_error('AttributeError', "'${image.type_name()}' object has no attribute 'pop'")
	}
	return image.pop_idx(0)!
}

fn (mut x HentaidadGallery) images(page string, emit Emit) ! {
	for url in x.image.iter()! {
		emit(extractor.image(url.str()))!
	}
}

struct HentaidadSearch {
	Hentaidad
}

fn (mut x HentaidadSearch) items() ! {
	x.send_galleries('${x.root}/search?${x.group(0)}')!
}

struct HentaidadTag {
	Hentaidad
}

fn (mut x HentaidadTag) items() ! {
	x.send_galleries('${x.root}/hentai/${x.group(0)}')!
}
