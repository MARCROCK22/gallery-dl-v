// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://wallhaven.cc/
module wallhaven

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Extractor, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category:         'wallhaven'
	filename_fmt:     '{category}_{id}_{resolution}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://wallhaven.cc'
	request_interval: '1.4'
}

pub const classes = [
	Class{
		...site
		name:          'WallhavenSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search[tags]}']
		archive_fmt:   's_{search[q]}_{id}'
		pattern:       r'(?:https?://)?wallhaven\.cc/search(?:/?\?([^#]+))?'
		example:       'https://wallhaven.cc/search?q=QUERY'
		new:           fn () Site {
			return &WallhavenSearch{}
		}
	},
	Class{
		...site
		name:          'WallhavenCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{username}', '{collection_id}']
		pattern:       r'(?:https?://)?wallhaven\.cc/user/([^/?#]+)/favorites/(\d+)'
		example:       'https://wallhaven.cc/user/USER/favorites/12345'
		new:           fn () Site {
			return &WallhavenCollection{}
		}
	},
	Class{
		...site
		name:        'WallhavenUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     r'(?:https?://)?wallhaven\.cc/user/([^/?#]+)/?$'
		example:     'https://wallhaven.cc/user/USER'
		new:         fn () Site {
			return &WallhavenUser{}
		}
	},
	Class{
		...site
		name:        'WallhavenCollectionsExtractor'
		subcategory: 'collections'
		pattern:     r'(?:https?://)?wallhaven\.cc/user/([^/?#]+)/favorites/?$'
		example:     'https://wallhaven.cc/user/USER/favorites'
		new:         fn () Site {
			return &WallhavenCollections{}
		}
	},
	Class{
		...site
		name:          'WallhavenUploadsExtractor'
		subcategory:   'uploads'
		directory_fmt: ['{category}', '{username}']
		archive_fmt:   'u_{username}_{id}'
		pattern:       r'(?:https?://)?wallhaven\.cc/user/([^/?#]+)/uploads'
		example:       'https://wallhaven.cc/user/USER/uploads'
		new:           fn () Site {
			return &WallhavenUploads{}
		}
	},
	Class{
		...site
		name:        'WallhavenImageExtractor'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:wallhaven\.cc/w/|whvn\.cc/|w\.wallhaven\.cc/[a-z]+/\w\w/wallhaven-)(\w+)'
		example:     'https://wallhaven.cc/w/ID'
		new:         fn () Site {
			return &WallhavenImage{}
		}
	},
]

// WallhavenSite is a site whose items() is items().
interface WallhavenSite {
	Site
mut:
	// wallpapers emits the relevant 'wallpaper' objects.
	wallpapers(emit Emit) !
	// metadata returns general metadata.
	metadata() !Value
}

// Wallhaven is the base of the wallhaven extractors.
struct Wallhaven {
	Extractor
mut:
	api &WallhavenAPI = unsafe { nil }
}

fn (mut x Wallhaven) init() ! {
	mut base := x.base()
	x.api = new_api(mut base)
}

fn items(mut s WallhavenSite) ! {
	mut x := s.base()
	metadata := s.metadata()!
	s.wallpapers(fn [mut x, metadata] (wp Value) ! {
		transform(wp)!
		wp.update(metadata)
		url := wp.get('url').str()
		x.yield_directory(wp)!
		x.yield_url(url, text.nameext_from_url(url, wp))!
	})!
}

fn (mut x Wallhaven) metadata() !Value {
	return value.none_
}

fn transform(wp Value) ! {
	wp.set('url', pop(wp, 'path')!)
	if wp.has('tags') {
		mut tags := []Value{}
		for t in wp.get('tags').iter()! {
			tags << t.at('name')!
		}
		wp.set('tags', tags)
	}
	wp.set('date', dt.parse_iso(pop(wp, 'created_at')!))
	wp.set('width', pop(wp, 'dimension_x')!)
	wp.set('height', pop(wp, 'dimension_y')!)
	wp.set('wh_category', wp.at('category')!)
}

// pop is wp.pop(key): a KeyError when the key is missing.
fn pop(wp Value, key string) !Value {
	val := wp.at(key)!
	wp.delete(key)
	return val
}

// WallhavenSearch is the extractor for search results on wallhaven.cc.
struct WallhavenSearch {
	Wallhaven
mut:
	params Value
}

fn (mut x WallhavenSearch) setup() ! {
	x.params = text.parse_query(x.group(0))
}

fn (mut x WallhavenSearch) items() ! {
	items(mut x)!
}

fn (mut x WallhavenSearch) wallpapers(emit Emit) ! {
	x.api.search(x.params, emit)!
}

fn (mut x WallhavenSearch) metadata() !Value {
	return value.dict({
		'search': x.params
	})
}

// WallhavenCollection is the extractor for a collection on wallhaven.cc.
struct WallhavenCollection {
	Wallhaven
mut:
	username      string
	collection_id string
}

fn (mut x WallhavenCollection) setup() ! {
	x.username, x.collection_id = x.group(0), x.group(1)
}

fn (mut x WallhavenCollection) items() ! {
	items(mut x)!
}

fn (mut x WallhavenCollection) wallpapers(emit Emit) ! {
	x.api.collection(x.username, x.collection_id, emit)!
}

fn (mut x WallhavenCollection) metadata() !Value {
	return v({
		'username':      x.username
		'collection_id': x.collection_id
	})
}

// WallhavenUser is the extractor for a wallhaven user.
struct WallhavenUser {
	Wallhaven
}

fn (mut x WallhavenUser) items() ! {
	base := '${x.root}/user/${x.group(0)}/'
	x.dispatch_extractors([
		['WallhavenUploadsExtractor', base + 'uploads'],
		['WallhavenCollectionsExtractor', base + 'favorites'],
	], default: ['uploads'])!
}

// WallhavenCollections is the extractor for all collections of a wallhaven user.
struct WallhavenCollections {
	Wallhaven
mut:
	username string
}

fn (mut x WallhavenCollections) setup() ! {
	x.username = x.group(0)
}

fn (mut x WallhavenCollections) items() ! {
	base := '${x.root}/user/${x.username}/favorites/'
	x.api.collections(x.username, fn [mut x, base] (collection Value) ! {
		collection.set('_extractor', 'WallhavenCollectionExtractor')
		url := base + collection.at('id')!.str()
		x.yield_queue(url, collection)!
	})!
}

// WallhavenUploads is the extractor for all uploads of a wallhaven user.
struct WallhavenUploads {
	Wallhaven
mut:
	username string
}

fn (mut x WallhavenUploads) setup() ! {
	x.username = x.group(0)
}

fn (mut x WallhavenUploads) items() ! {
	items(mut x)!
}

fn (mut x WallhavenUploads) wallpapers(emit Emit) ! {
	params := v({
		'q': '@' + x.username
	})
	x.api.search(params, emit)!
}

fn (mut x WallhavenUploads) metadata() !Value {
	return v({
		'username': x.username
	})
}

// WallhavenImage is the extractor for an individual wallpaper on wallhaven.cc.
struct WallhavenImage {
	Wallhaven
mut:
	wallpaper_id string
}

fn (mut x WallhavenImage) setup() ! {
	x.wallpaper_id = x.group(0)
}

fn (mut x WallhavenImage) items() ! {
	items(mut x)!
}

fn (mut x WallhavenImage) wallpapers(emit Emit) ! {
	emit(x.api.info(x.wallpaper_id)!)!
}

// WallhavenAPI is an interface for wallhaven's API
//
// Ref: https://wallhaven.cc/help/api
@[heap]
struct WallhavenAPI {
	headers map[string]string
mut:
	x &Extractor
}

fn new_api(mut x Extractor) &WallhavenAPI {
	mut key := x.config('api-key')
	if key.is_none() {
		key = v('25HYZenXTICjzBZXzFSg98uJtcQVrDs2')
		x.log.debug('Using default API Key')
	} else {
		x.log.debug('Using custom API Key')
	}
	return &WallhavenAPI{
		x:       x
		headers: {
			'X-API-Key': key.str()
		}
	}
}

fn (mut a WallhavenAPI) info(wallpaper_id string) !Value {
	endpoint := '/v1/w/' + wallpaper_id
	return a.call(endpoint, value.none_)!.at('data')!
}

fn (mut a WallhavenAPI) collection(username string, collection_id string, emit Emit) ! {
	endpoint := '/v1/collections/${username}/${collection_id}'
	a.pagination(endpoint, value.none_, value.none_, emit)!
}

fn (mut a WallhavenAPI) collections(username string, emit Emit) ! {
	endpoint := '/v1/collections/' + username
	a.pagination(endpoint, value.none_, v(false), emit)!
}

fn (mut a WallhavenAPI) search(params Value, emit Emit) ! {
	endpoint := '/v1/search'
	a.pagination(endpoint, params, value.none_, emit)!
}

fn (mut a WallhavenAPI) call(endpoint string, params Value) !Value {
	url := 'https://wallhaven.cc/api' + endpoint

	for {
		response := a.x.request(url, params: params, headers: a.headers, fatal: .none_)!

		if response.status < 400 {
			return response.json()!
		}
		if response.status == 429 {
			a.x.wait(seconds: 60)!
			continue
		}

		a.x.log.debug('Server response: ${response.text()}')
		return exception.abort('API request failed (${response.status} ${response.reason})')
	}
	return value.none_
}

fn (mut a WallhavenAPI) pagination(endpoint string, params_ptr_ Value, metadata_ Value, emit Emit) ! {
	mut params_ptr := params_ptr_
	params := if params_ptr.is_none() { value.new_dict() } else { params_ptr.copy() }
	metadata := metadata_.or_none(a.x.config('metadata')).truthy()

	for {
		data := a.call(endpoint, params)!

		meta := data.get('meta')
		if !params_ptr.is_none() {
			if meta.truthy() && meta.has('query') {
				query := meta.get('query')
				if query.is_dict() {
					params_ptr.set('tags', query.get('tag'))
					params_ptr.set('tag_id', query.get('id'))
				} else {
					params_ptr.set('tags', query)
					params_ptr.set('tag_id', 0)
				}
			}
			params_ptr = value.none_
		}

		for wp in data.at('data')!.iter()! {
			emit(if metadata { a.info(wp.at('id')!.str())! } else { wp })!
		}

		if !meta.truthy() || meta.at('current_page')!.compare(meta.at('last_page')!)! >= 0 {
			return
		}
		params.set('page', meta.at('current_page')!.to_int()!.int() + 1)
	}
}
