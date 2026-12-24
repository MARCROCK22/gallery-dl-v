// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://unsplash.com/
module unsplash

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?unsplash\.com'

// site is what the classes have in common.
const site = Class{
	category:      'unsplash'
	directory_fmt: ['{category}', '{user[username]}']
	filename_fmt:  '{id}.{extension}'
	archive_fmt:   '{id}'
	root:          'https://unsplash.com'
}

pub const classes = [
	Class{
		...site
		name:        'UnsplashImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + '/photos/([^/?#]+)'
		example:     'https://unsplash.com/photos/ID'
		new:         fn () Site {
			return &UnsplashImage{}
		}
	},
	Class{
		...site
		name:        'UnsplashUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/@(\w+)/?$'
		example:     'https://unsplash.com/@USER'
		new:         fn () Site {
			return &UnsplashUser{}
		}
	},
	Class{
		...site
		name:        'UnsplashFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     base_pattern + r'/@(\w+)/likes'
		example:     'https://unsplash.com/@USER/likes'
		new:         fn () Site {
			return &UnsplashFavorite{}
		}
	},
	Class{
		...site
		name:        'UnsplashCollectionExtractor'
		subcategory: 'collection'
		pattern:     base_pattern + '/collections/([^/?#]+)(?:/([^/?#]+))?'
		example:     'https://unsplash.com/collections/12345/TITLE'
		new:         fn () Site {
			return &UnsplashCollection{}
		}
	},
	Class{
		...site
		name:        'UnsplashSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/s/photos/([^/?#]+)(?:\?([^#]+))?'
		example:     'https://unsplash.com/s/photos/QUERY'
		new:         fn () Site {
			return &UnsplashSearch{}
		}
	},
]

// Unsplash is the base of the unsplash extractors.
struct Unsplash {
	extractor.Extractor
mut:
	page_start int = 1
	per_page   int = 20
	item       string
}

// UnsplashSite is a site whose items() is photo_items().
interface UnsplashSite {
	Site
mut:
	// metadata returns a dict with general metadata, or None.
	metadata() Value
	// photos emits the relevant photos.
	photos(emit Emit) !
}

fn (mut x Unsplash) setup() ! {
	x.item = x.group(0)
}

// photo_items is upstream's UnsplashExtractor.items().
fn photo_items(mut s UnsplashSite) ! {
	mut x := s.base()
	format := x.config('format').or_(v('raw')).str()
	metadata := s.metadata()

	s.photos(fn [mut x, format, metadata] (photo Value) ! {
		util.delete_items(photo, ['current_user_collections', 'related_collections'])
		url := photo.at('urls', format)!.str()
		text.nameext_from_url(url, photo)

		if metadata.truthy() {
			photo.update(metadata)
		}
		photo.set('extension', 'jpg')
		photo.set('date', dt.parse_iso(photo.at('created_at')!))
		if photo.has('tags') {
			tags := value.new_list()
			for tag in photo.get('tags').iter()! {
				tags.push(tag.at('title')!)
			}
			photo.set('tags', tags)
		}

		x.yield_directory(photo)!
		x.yield_url(url, photo)!
	})!
}

fn (mut x Unsplash) metadata() Value {
	return value.none_
}

fn (mut x Unsplash) skip_files(num int) !int {
	pages := num / x.per_page
	x.page_start += pages
	return pages * x.per_page
}

fn (mut x Unsplash) pagination(url string, params Value, results bool, emit Emit) ! {
	mut pnum := x.page_start
	params.set('per_page', x.per_page)
	params.set('page', pnum)

	for {
		mut photos := x.request_json(url, params: params)!
		if results {
			photos = photos.at('results')!
		}
		for photo in photos.iter()! {
			emit(photo)!
		}

		if photos.len() < x.per_page {
			return
		}
		pnum++
		params.set('page', pnum)
	}
}

// UnsplashImage is for a single unsplash photo.
struct UnsplashImage {
	Unsplash
}

fn (mut x UnsplashImage) items() ! {
	photo_items(mut x)!
}

fn (mut x UnsplashImage) photos(emit Emit) ! {
	url := '${x.root}/napi/photos/${x.item}'
	emit(x.request_json(url)!)!
}

// UnsplashUser is for all photos of an unsplash user.
struct UnsplashUser {
	Unsplash
}

fn (mut x UnsplashUser) items() ! {
	photo_items(mut x)!
}

fn (mut x UnsplashUser) photos(emit Emit) ! {
	url := '${x.root}/napi/users/${x.item}/photos'
	params := value.dict({
		'order_by': v('latest')
	})
	x.pagination(url, params, false, emit)!
}

// UnsplashFavorite is for all likes of an unsplash user.
struct UnsplashFavorite {
	Unsplash
}

fn (mut x UnsplashFavorite) items() ! {
	photo_items(mut x)!
}

fn (mut x UnsplashFavorite) photos(emit Emit) ! {
	url := '${x.root}/napi/users/${x.item}/likes'
	params := value.dict({
		'order_by': v('latest')
	})
	x.pagination(url, params, false, emit)!
}

struct UnsplashCollection {
	Unsplash
mut:
	title string
}

fn (mut x UnsplashCollection) setup() ! {
	x.Unsplash.setup()!
	x.title = x.group(1)
}

fn (mut x UnsplashCollection) items() ! {
	photo_items(mut x)!
}

fn (mut x UnsplashCollection) metadata() Value {
	return v({
		'collection_id':    x.item
		'collection_title': x.title
	})
}

fn (mut x UnsplashCollection) photos(emit Emit) ! {
	url := '${x.root}/napi/collections/${x.item}/photos'
	params := value.dict({
		'order_by': v('latest')
	})
	x.pagination(url, params, false, emit)!
}

struct UnsplashSearch {
	Unsplash
mut:
	query string
}

fn (mut x UnsplashSearch) setup() ! {
	x.Unsplash.setup()!
	x.query = x.group(1)
}

fn (mut x UnsplashSearch) items() ! {
	photo_items(mut x)!
}

fn (mut x UnsplashSearch) photos(emit Emit) ! {
	url := x.root + '/napi/search/photos'
	params := value.dict({
		'query': v(text.unquote(x.item.replace('-', ' ')))
	})
	if x.query != '' {
		params.update(text.parse_query(x.query))
	}
	x.pagination(url, params, true, emit)!
}
