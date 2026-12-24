// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://pexels.com/
module pexels

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?pexels\.com'

// site is what the classes have in common.
const site = Class{
	category:             'pexels'
	archive_fmt:          '{id}'
	root:                 'https://www.pexels.com'
	request_interval:     '1.0-2.0'
	request_interval_min: 0.5
}

pub const classes = [
	Class{
		...site
		name:          'PexelsCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', 'Collections', '{collection}']
		pattern:       base_pattern + r'/collections/((?:[^/?#]*-)?(\w+))'
		example:       'https://www.pexels.com/collections/SLUG-a1b2c3/'
		new:           fn () Site {
			return &PexelsCollection{}
		}
	},
	Class{
		...site
		name:          'PexelsSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Searches', '{search_tags}']
		pattern:       base_pattern + '/search/([^/?#]+)'
		example:       'https://www.pexels.com/search/QUERY/'
		new:           fn () Site {
			return &PexelsSearch{}
		}
	},
	Class{
		...site
		name:          'PexelsUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '@{user[slug]}']
		pattern:       base_pattern + r'/(@(?:(?:[^/?#]*-)?(\d+)|[^/?#]+))'
		example:       'https://www.pexels.com/@USER-12345/'
		new:           fn () Site {
			return &PexelsUser{}
		}
	},
	Class{
		...site
		name:        'PexelsImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/photo/((?:[^/?#]*-)?\d+)'
		example:     'https://www.pexels.com/photo/SLUG-12345/'
		new:         fn () Site {
			return &PexelsImage{}
		}
	},
]

// PexelsSite is what PexelsExtractor.items() calls.
interface PexelsSite {
	Site
mut:
	metadata() !Value
	posts(emit Emit) !
}

struct Pexels {
	extractor.Extractor
mut:
	api &PexelsAPI = unsafe { nil }
}

fn (mut x Pexels) init() ! {
	x.api = &PexelsAPI{
		extractor: x.base()
	}
}

fn (mut x Pexels) metadata() !Value {
	return new_dict()
}

// post_items is PexelsExtractor.items().
fn post_items(mut s PexelsSite) ! {
	mut x := s.base()
	metadata := s.metadata()!

	s.posts(fn [mut x, metadata] (item Value) ! {
		mut post := item
		if item.has('attributes') {
			post = item.at('attributes')!
			post.set('type', item.at('type')!)
		}

		post.update(metadata)
		post.set('date', dt.parse_iso(value.slice(post.at('created_at')!.to_str()!, 0, -5)))

		mut url := ''
		mut name := ''
		if post.has('image') {
			mut query := ''
			url, _, query = text.partition(post.at('image', 'download_link')!.as_str('partition')!,
				'?')
			name = text.extr(query, '&dl=', '&')
		} else if post.has('video') {
			video := post.at('video')!
			name = video.at('src')!.s
			url = video.at('download_link')!.str()
		} else {
			x.log.warning('${post.get('id')}: Unsupported post type')
			return
		}

		x.yield_directory(post)!
		x.yield_url(url, text.nameext_from_url(name, post))!
	})!
}

// PexelsCollection is for a pexels.com collection.
struct PexelsCollection {
	Pexels
}

fn (mut x PexelsCollection) items() ! {
	post_items(mut x)!
}

fn (mut x PexelsCollection) metadata() !Value {
	return v({
		'collection':    x.group(0)
		'collection_id': x.group(1)
	})
}

fn (mut x PexelsCollection) posts(emit Emit) ! {
	x.api.collections_media(x.group(1), emit)!
}

// PexelsSearch is for pexels.com search results.
struct PexelsSearch {
	Pexels
}

fn (mut x PexelsSearch) items() ! {
	post_items(mut x)!
}

fn (mut x PexelsSearch) metadata() !Value {
	return v({
		'search_tags': x.group(0)
	})
}

fn (mut x PexelsSearch) posts(emit Emit) ! {
	x.api.search_photos(x.group(0), emit)!
}

// PexelsUser is for pexels.com user galleries.
struct PexelsUser {
	Pexels
}

fn (mut x PexelsUser) items() ! {
	post_items(mut x)!
}

fn (mut x PexelsUser) posts(emit Emit) ! {
	x.api.users_media_recent(if x.group(1) != '' { x.group(1) } else { x.group(0) }, emit)!
}

struct PexelsImage {
	Pexels
}

fn (mut x PexelsImage) items() ! {
	post_items(mut x)!
}

fn (mut x PexelsImage) posts(emit Emit) ! {
	url := '${x.root}/photo/${x.group(0)}/'
	page := x.request(url)!.text()
	emit(x.extract_nextdata(page)!.at('props', 'pageProps', 'medium')!)!
}

// PexelsAPI is the interface for the Pexels Web API.
@[heap]
struct PexelsAPI {
	root    string            = 'https://www.pexels.com/en-us/api'
	headers map[string]string = {
		'Accept':                        '*/*'
		'Content-Type':                  'application/json'
		'secret-key':                    'H2jk9uKnhRmL6WPwh89zBezWvr'
		'Authorization':                 ''
		'X-Forwarded-CF-Connecting-IP':  ''
		'X-Forwarded-HTTP_CF_IPCOUNTRY': ''
		'X-Forwarded-CF-IPRegionCode':   ''
		'X-Client-Type':                 'react'
		'Sec-Fetch-Dest':                'empty'
		'Sec-Fetch-Mode':                'cors'
		'Sec-Fetch-Site':                'same-origin'
		'Priority':                      'u=4'
	}
mut:
	extractor &extractor.Extractor
}

fn (mut a PexelsAPI) collections_media(collection_id string, emit Emit) ! {
	endpoint := '/v3/collections/${collection_id}/media'
	params := v({
		'page':     '1'
		'per_page': '24'
	})
	a.pagination(endpoint, params, emit)!
}

fn (mut a PexelsAPI) search_photos(query string, emit Emit) ! {
	endpoint := '/v3/search/photos'
	params := v({
		'query':       query
		'page':        '1'
		'per_page':    '24'
		'orientation': 'all'
		'size':        'all'
		'color':       'all'
		'sort':        'popular'
	})
	a.pagination(endpoint, params, emit)!
}

fn (mut a PexelsAPI) users_media_recent(user_id string, emit Emit) ! {
	endpoint := '/v3/users/${user_id}/media/recent'
	params := v({
		'page':     '1'
		'per_page': '24'
	})
	a.pagination(endpoint, params, emit)!
}

fn (mut a PexelsAPI) call(endpoint string, params Value) !Value {
	url := a.root + endpoint

	for {
		response := a.extractor.request(url, params: params, headers: a.headers, fatal: .none_)!

		if response.status < 300 {
			return response.json()!
		} else if response.status == 429 {
			a.extractor.wait(seconds: 600)!
		} else {
			a.extractor.log.debug(response.text())
			return exception.abort('API request failed')
		}
	}
	return value.none_
}

fn (mut a PexelsAPI) pagination(endpoint string, params Value, emit Emit) ! {
	for {
		data := a.call(endpoint, params)!

		for post in data.at('data')!.iter()! {
			emit(post)!
		}

		pagination := data.at('pagination')!
		page := pagination.at('current_page')!
		if page.compare(pagination.at('total_pages')!)! >= 0 {
			return
		}
		params.set('page', page.int() + 1)
	}
}
