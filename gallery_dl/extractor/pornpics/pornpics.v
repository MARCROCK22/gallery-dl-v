// Copyright 2023-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.pornpics.com/
module pornpics

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?pornpics\.com(?:/\w\w)?'

// site is what the classes have in common.
const site = Class{
	category:         'pornpics'
	root:             'https://www.pornpics.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...extractor.gallery_class
		name:             'PornpicsGalleryExtractor'
		category:         'pornpics'
		root:             'https://www.pornpics.com'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'/galleries/((?:[^/?#]+-)?(\d+))'
		example:          'https://www.pornpics.com/galleries/TITLE-12345/'
		new:              fn () Site {
			return &Gallery{}
		}
	},
	Class{
		...site
		name:        'PornpicsTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '/tags/([^/?#]+)'
		example:     'https://www.pornpics.com/tags/TAGS/'
		new:         fn () Site {
			return &Tag{}
		}
	},
	Class{
		...site
		name:        'PornpicsSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/(?:\?q=|pornstars/|channels/)([^/&#]+)'
		example:     'https://www.pornpics.com/?q=QUERY'
		new:         fn () Site {
			return &Search{}
		}
	},
	Class{
		...site
		name:        'PornpicsListingExtractor'
		subcategory: 'listing'
		pattern:     base_pattern + '/(popular|recent|rating|likes|views|comments)/?\$'
		example:     'https://www.pornpics.com/popular/'
		new:         fn () Site {
			return &Listing{}
		}
	},
	Class{
		...site
		name:        'PornpicsCategoryExtractor'
		subcategory: 'category'
		pattern:     base_pattern + '/([^/?#]+)/?\$'
		example:     'https://www.pornpics.com/ass/'
		new:         fn () Site {
			return &Category{}
		}
	},
]

// Pornpics is the base of the pornpics extractors.
struct Pornpics {
	extractor.Extractor
}

// queue sends a gallery to its extractor: the loop of upstream's items().
fn (mut x Pornpics) queue(gallery Value) ! {
	gallery.set('_extractor', 'PornpicsGalleryExtractor')
	x.yield_queue(gallery.at('g_url')!.str(), gallery)!
}

// pagination_items is items() for the galleries of upstream's _pagination(). `query` is None for a
// page whose first galleries are in its HTML.
fn (mut x Pornpics) pagination_items(url string, query Value) ! {
	mut params := query
	if params.is_none() {
		// fetch first 20 galleries from HTML
		// since '"offset": 0' does not return a JSON response
		page := x.request(url)!.text()
		for href in text.extract_iter(page, 'class="rel-link" href="', '"') {
			if href == '' {
				return value.new_error('IndexError', 'string index out of range')
			}
			x.queue(value.dict({
				'g_url': v(if href[0] == `/` { x.root + href } else { href })
			}))!
		}
		params = value.dict({
			'offset': v(20)
		})
	}

	params.set('limit', 20)
	limit := 10
	mut offset := params.get('offset').int()

	headers := {
		'Referer':      if offset != 0 { url } else { x.root + '/' }
		'Content-Type': 'application/json'
	}

	for {
		galleries := x.request_json(url, params: params, headers: headers)!
		for gallery in galleries.iter()! {
			x.queue(gallery)!
		}

		if galleries.len() < limit {
			break
		}
		offset += galleries.len()
		params.set('offset', offset)
	}
}

// Gallery is for pornpics galleries
struct Gallery {
	extractor.GalleryExtractor
}

fn (mut x Gallery) setup() ! {
	x.page_url = '${x.root}/galleries/${x.group(0)}/'
}

fn (mut x Gallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Gallery) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	slug, _, _ := text.rpartition(extr.get('/galleries/', '/'), '-')

	return value.dict({
		'gallery_id': v(text.parse_int(x.group(1)))
		'slug':       v(slug)
		'title':      v(text.unescape(extr.get('<h1>', '<')))
		'channel':    v(sorted_html(extr.get('>Channel:&nbsp;', '</div>')))
		'models':     v(sorted_html(extr.get('>Models:', '<span class="suggest')))
		'categories': v(sorted_html(extr.get('>Categories:', '<span class="suggest')))
		'tags':       v(sorted_html(extr.get('>Tags:', ' </div>')))
		'views':      v(text.parse_int(extr.get('>Views:', '<').replace(',', '')))
	})
}

fn sorted_html(txt string) []string {
	mut parts := text.split_html(txt)
	parts.sort()
	return parts
}

fn (mut x Gallery) images(page string, emit Emit) ! {
	for url in text.extract_iter(page, "class='rel-link' href='", "'") {
		emit(extractor.image(url))!
	}
}

// Tag is for galleries from pornpics tag searches
struct Tag {
	Pornpics
}

fn (mut x Tag) items() ! {
	x.pagination_items('${x.root}/tags/${x.group(0)}/', value.none_)!
}

// Search is for galleries from pornpics search results
struct Search {
	Pornpics
}

fn (mut x Search) items() ! {
	query := x.group(0).trim_string_right('-1')

	x.pagination_items(x.root + '/search/srch.php', value.dict({
		'q':      v(query.replace('-', ' '))
		'lang':   v('en')
		'offset': v(0)
	}))!
}

// Listing is for galleries from pornpics listing pages
//
// These pages (popular, recent, etc.) don't support JSON pagination
// and use single quotes in HTML, unlike category pages.
struct Listing {
	Pornpics
}

fn (mut x Listing) items() ! {
	page := x.request('${x.root}/${x.group(0)}/')!.text()
	for href in text.extract_iter(page, "class='rel-link' href='", "'") {
		x.queue(value.dict({
			'g_url': v(href)
		}))!
	}
}

// Category is for galleries from pornpics categories
struct Category {
	Pornpics
}

fn (mut x Category) items() ! {
	x.pagination_items('${x.root}/${x.group(0)}/', value.none_)!
}
