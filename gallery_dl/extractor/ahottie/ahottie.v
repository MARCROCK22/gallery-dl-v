// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://ahottie.top/
module ahottie

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?ahottie\.top'

// site is what the classes have in common.
const site = Class{
	category: 'ahottie'
	root:     'https://ahottie.top'
}

pub const classes = [
	Class{
		...site
		name:          'AhottieGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{date:%Y-%m-%d} {title} ({gallery_id})']
		filename_fmt:  '{num:>03}.{extension}'
		archive_fmt:   '{gallery_id}_{num}_{filename}'
		pattern:       base_pattern + r'(/albums/(\w+))'
		example:       'https://ahottie.top/albums/1234567890'
		new:           fn () Site {
			return &Gallery{}
		}
	},
	Class{
		...site
		name:        'AhottieTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '/tags/([^/?#]+)'
		example:     'https://ahottie.top/tags/TAG'
		new:         fn () Site {
			return &Tag{}
		}
	},
	Class{
		...site
		name:        'AhottieSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search/?\?([^#]+)'
		example:     'https://ahottie.top/search?kw=QUERY'
		new:         fn () Site {
			return &Search{}
		}
	},
]

// Ahottie is the base of the other extractors.
struct Ahottie {
	extractor.Extractor
}

// queue_albums is AhottieExtractor.items(), with what albums() returns: self._pagination(url, params).
fn (mut x Ahottie) queue_albums(url string, params Value) ! {
	x.pagination(url, params, fn [mut x] (album Value) ! {
		x.yield_queue(album.at('url')!.str(), album)!
	})!
}

fn (mut x Ahottie) pagination(url string, params Value, emit Emit) ! {
	params.set('page', text.parse_int(params.get('page'), 1))

	for {
		page := x.request(url, params: params)!.text()

		for album in text.extract_iter(page, '<div class="relative">', '</div>') {
			emit(value.dict({
				'url':        v(text.extr(album, ' href="', '"'))
				'title':      v(text.unquote(text.extr(album, ' alt="', '"')))
				'date':       v(dt.parse_iso(text.extr(album, ' datetime="', '"')))
				'_extractor': v('AhottieGalleryExtractor')
			}))!
		}

		if !page.contains('rel="next"') {
			break
		}
		params.set('page', params.get('page').int() + 1)
	}
}

struct Gallery {
	extractor.GalleryExtractor
}

fn (mut x Gallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Gallery) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	data := new_dict()
	data.set('gallery_id', x.group(1))
	title, _, _ := text.rpartition(extr.get('<title>', '<'), ' | ')
	data.set('title', text.unescape(title))
	data.set('date', dt.parse_iso(extr.get('datetime="', '"')))
	data.set('tags', text.split_html(extr.get('<i ', '</div>'))#[1..].clone())
	return data
}

fn (mut x Gallery) images(first_page string, emit Emit) ! {
	mut page := first_page
	data := value.dict({
		'_http_headers':  value.dict({
			'Referer': value.none_
		})
		'_http_validate': value.func('_validate', fn (args []Value) !Value {
			return v(validate(args[0]))
		})
	})

	for {
		mut pos := (page.index('<time ') or { -1 }) + 1
		for url in text.extract_iter(page, '" src="', '"', pos) {
			emit(extractor.image(url, data))!
		}

		pos = text.index(page, 'rel="next"', pos) or { break }
		page = x.request(text.rextr(page, 'href="', '"', pos: pos))!.text()
	}
}

fn validate(response Value) bool {
	headers := response.get('headers')
	return !(headers.get('content-length') == v('2421')
		&& headers.get('content-type') == v('image/jpeg'))
}

struct Tag {
	Ahottie
}

fn (mut x Tag) items() ! {
	tag := x.group(0)
	x.kwdict.set('search_tags', text.unquote(tag))
	x.queue_albums('${x.root}/tags/${tag}', new_dict())!
}

struct Search {
	Ahottie
}

fn (mut x Search) items() ! {
	params := text.parse_query(x.group(0))
	x.kwdict.set('search_tags', params.get('kw'))
	x.queue_albums('${x.root}/search', params)!
}
