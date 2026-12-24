// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.simply-hentai.com/
module simplyhentai

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?simply-hentai\.com'

const root_api = 'https://api-v3.simply-hentai.com'

// site is what the classes have in common.
const site = Class{
	category: 'simplyhentai'
	root:     'https://www.simply-hentai.com'
	browser:  'firefox'
}

pub const classes = [
	Class{
		...site
		name:        'SimplyhentaiSeriesExtractor'
		subcategory: 'series'
		pattern:     base_pattern + r'/series/([^/?#]+)(?:/tag-([^/?#]+))?(?:/sort-([^/?#]+))?(?:/page-(\d+))?(?:\?([^#]+))?'
		example:     'https://www.simply-hentai.com/series/SLUG'
		new:         fn () Site {
			return &SimplyhentaiSeries{}
		}
	},
	Class{
		...site
		name:        'SimplyhentaiMangaExtractor'
		subcategory: 'manga'
		pattern:     base_pattern + r'/2-mangas(?:/sort-([^/?#]+))?(?:/page-(\d+))?(?:\?([^#]+))?'
		example:     'https://www.simply-hentai.com/2-mangas'
		new:         fn () Site {
			return &SimplyhentaiManga{}
		}
	},
	Class{
		...site
		name:        'SimplyhentaiTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'/(parody|tag|character|collection|artist|translator)/([^/?#]+)(?:/tag-([^/?#]+))?(?:/sort-([^/?#]+))?(?:/page-(\d+))?(?:\?([^#]+))?'
		example:     'https://www.simply-hentai.com/tag/TAG'
		new:         fn () Site {
			return &SimplyhentaiTag{}
		}
	},
	Class{
		...site
		name:        'SimplyhentaiLanguageExtractor'
		subcategory: 'language'
		pattern:     base_pattern + r'/language/([^/?#]+)(?:/sort-([^/?#]+))?(?:/page-(\d+))?(?:\?([^#]+))?'
		example:     'https://www.simply-hentai.com/language/LANG'
		new:         fn () Site {
			return &SimplyhentaiLanguage{}
		}
	},
	Class{
		...site
		name:          'SimplyhentaiGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{gallery_id} {title}']
		filename_fmt:  '{category}_{gallery_id}_{num:>03}.{extension}'
		archive_fmt:   '{id}'
		pattern:       base_pattern + '/[^/?#]+/([^/?#]+)'
		example:       'https://www.simply-hentai.com/SERIES/SLUG'
		new:           fn () Site {
			return &SimplyhentaiGallery{}
		}
	},
]

fn request_api(mut x extractor.Extractor, endpoint string, params Value) !Value {
	url := '${root_api}/v3${endpoint}'
	return x.request_json(url,
		params:  params
		headers: {
			'Referer': x.root + '/'
			'Origin':  x.root
		}
	)!
}

struct Simplyhentai {
	extractor.Extractor
}

// send_galleries is SimplyhentaiExtractor.items(), with the galleries of _pagination().
fn (mut x Simplyhentai) send_galleries(endpoint string, params Value) ! {
	x.pagination(endpoint, params, fn [mut x] (gallery Value) ! {
		gallery.set('_extractor', 'SimplyhentaiGalleryExtractor')
		s := gallery.get('series')
		series := if s.truthy() { s.at('slug')! } else { v('8-original-work') }
		url := '${x.root}/${series}/${gallery.at('slug')!}'
		x.yield_queue(url, gallery)!
	})!
}

fn (mut x Simplyhentai) pagination(endpoint string, params Value, emit Emit) ! {
	mut page := text.parse_int(params.get('page'), 1)
	params.set('page', page)

	mut base := x.base()
	for {
		data := request_api(mut base, endpoint, params)!

		mut galleries := data.at('data')!
		if galleries.is_dict() {
			galleries = galleries.at('albums')!
		}
		for gallery in galleries.iter()! {
			emit(gallery)!
		}

		pages := data.at('pagination', 'pages') or { break }
		if v(page).compare(pages) or { break } >= 0 {
			break
		}
		page++
		params.set('page', page)
	}
}

// set_group sets a parameter to a group of the URL, if it is there.
fn (x &Simplyhentai) set_group(params Value, name string, index int) {
	if x.has_group(index) {
		params.set(name, x.group(index))
	}
}

struct SimplyhentaiSeries {
	Simplyhentai
}

fn (mut x SimplyhentaiSeries) items() ! {
	params := text.parse_query(x.group(4))
	x.set_group(params, 'tag_slug', 1)
	x.set_group(params, 'sort', 2)
	x.set_group(params, 'page', 3)
	x.send_galleries('/series/' + x.group(0), params)!
}

struct SimplyhentaiManga {
	Simplyhentai
}

fn (mut x SimplyhentaiManga) items() ! {
	params := text.parse_query(x.group(2))
	x.set_group(params, 'sort', 0)
	x.set_group(params, 'page', 1)
	x.send_galleries('/mangas', params)!
}

struct SimplyhentaiTag {
	Simplyhentai
}

fn (mut x SimplyhentaiTag) items() ! {
	type_, slug := x.group(0), x.group(1)
	params := text.parse_query(x.group(5))
	mut endpoint := ''
	if type_ == 'collection' {
		endpoint = '/collection/' + slug
	} else {
		endpoint = '/tag/' + slug
		params.set('type', type_)
	}
	x.set_group(params, 'tag_slug', 2)
	x.set_group(params, 'sort', 3)
	x.set_group(params, 'page', 4)
	x.send_galleries(endpoint, params)!
}

struct SimplyhentaiLanguage {
	Simplyhentai
}

fn (mut x SimplyhentaiLanguage) items() ! {
	params := text.parse_query(x.group(3))
	params.set('type', 'language')
	x.set_group(params, 'sort', 1)
	x.set_group(params, 'page', 2)
	x.send_galleries('/tag/' + x.group(0), params)!
}

struct SimplyhentaiGallery {
	extractor.GalleryExtractor
mut:
	files    Value
	endpoint string // of the files, if `files` does not have all of them
}

fn (mut x SimplyhentaiGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x SimplyhentaiGallery) metadata(_ string) !Value {
	mut base := x.base()
	endpoint := '/manga/' + x.group(0)
	data := request_api(mut base, endpoint, value.none_)!.at('data')!
	id := data.at('id')!
	data.delete('id')
	data.set('gallery_id', id)
	series := data.get('series')
	data.set('series', if series.truthy() { series.get('title') } else { series })
	data.set('date', dt.parse_iso(data.get('created_at')))

	for key in ['artists', 'characters', 'parodies', 'tags', 'translators'] {
		titles := value.new_list()
		for t in data.get(key).or_(value.new_list()).iter()! {
			titles.push(t.at('title')!)
		}
		data.set(key, titles)
	}

	data.delete('related')
	x.files = if data.has('images') { data.pop('images') } else { value.tuple([]) }
	if data.get_or('image_count', 32).compare(v(12))! > 0 {
		x.endpoint = endpoint + '/pages'
	}

	if language := data.at('language', 'name') {
		data.set('language', language)
		if language.is_none() {
			data.set('lang', value.none_)
		} else if language.is_str() {
			code := util.language_to_code(language.s)
			data.set('lang', if code != '' { v(code) } else { value.none_ })
		}
	}

	if cover := data.pop('preview').at('sizes', 'full') {
		data.set('cover', cover)
	}

	return data
}

fn (mut x SimplyhentaiGallery) images(_ string, emit Emit) ! {
	mut imgs := x.files
	if x.endpoint != '' {
		mut base := x.base()
		imgs = request_api(mut base, x.endpoint, value.none_)!.at('data', 'pages')!
	}
	for img in imgs.iter()! {
		emit(extractor.image(img.at('sizes', 'full')!.str(), value.dict({
			'id': img.at('id')!
		})))!
	}
}
