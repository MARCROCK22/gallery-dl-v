// Copyright 2020-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://redgifs.com/
module redgifs

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

// site is what the classes have in common.
const site = Class{
	category:     'redgifs'
	filename_fmt: '{category}_{gallery:?//[:11]}{num:?_/_/>02}{id}.{extension}'
	archive_fmt:  '{id}'
	root:         'https://www.redgifs.com'
}

pub const classes = [
	Class{
		...site
		name:          'RedgifsUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{userName}']
		pattern:       r'(?:https?://)?(?:\w+\.)?redgifs\.com/users/([^/?#]+)/?(?:\?([^#]+))?$'
		example:       'https://www.redgifs.com/users/USER'
		new:           fn () Site {
			return &RedgifsUser{}
		}
	},
	Class{
		...site
		name:          'RedgifsCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{collection[userName]}', '{collection[folderName]}']
		archive_fmt:   '{collection[folderId]}_{id}'
		pattern:       r'(?:https?://)?(?:www\.)?redgifs\.com/users/([^/?#]+)/collections/([^/?#]+)'
		example:       'https://www.redgifs.com/users/USER/collections/ID'
		new:           fn () Site {
			return &RedgifsCollection{}
		}
	},
	Class{
		...site
		name:        'RedgifsCollectionsExtractor'
		subcategory: 'collections'
		pattern:     r'(?:https?://)?(?:www\.)?redgifs\.com/users/([^/?#]+)/collections/?$'
		example:     'https://www.redgifs.com/users/USER/collections'
		new:         fn () Site {
			return &RedgifsCollections{}
		}
	},
	Class{
		...site
		name:        'RedgifsNichesExtractor'
		subcategory: 'niches'
		pattern:     r'(?:https?://)?(?:www\.)?redgifs\.com/niches/([^/?#]+)/?(?:\?([^#]+))?$'
		example:     'https://www.redgifs.com/niches/NAME'
		new:         fn () Site {
			return &RedgifsNiches{}
		}
	},
	Class{
		...site
		name:          'RedgifsSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search}']
		pattern:       r'(?:https?://)?(?:\w+\.)?redgifs\.com/(?:gifs/([^/?#]+)|search(?:/gifs)?()|browse)(?:/?\?([^#]+))?'
		example:       'https://www.redgifs.com/gifs/TAG'
		new:           fn () Site {
			return &RedgifsSearch{}
		}
	},
	Class{
		...site
		name:        'RedgifsImageExtractor'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:(?:\w+\.)?redgifs\.com/(?:watch|ifr)|(?:\w+\.)?gfycat\.com(?:/gifs/detail|/\w+)?|(?:www\.)?gifdeliverynetwork\.com|i\.redgifs\.com/i)/([A-Za-z0-9]+)'
		example:     'https://redgifs.com/watch/ID'
		new:         fn () Site {
			return &RedgifsImage{}
		}
	},
]

// Redgifs is the base of the redgifs extractors.
struct Redgifs {
	extractor.Extractor
mut:
	key        string
	page_start i64         = 1
	per_page   int         = 100
	api        &RedgifsAPI = unsafe { nil }
	formats    Value
}

// GifSite is a site whose items() is gif_items().
interface GifSite {
	Site
mut:
	metadata() !Value
	gifs(emit Emit) !
}

fn (mut x Redgifs) redgifs() &Redgifs {
	return unsafe { &x }
}

fn (mut x Redgifs) setup() ! {
	x.key = x.group(0)
}

fn (mut x Redgifs) init() ! {
	x.api = new_api(mut x)

	formats := x.config('format')
	x.formats = if formats.is_none() {
		v(['hd', 'sd', 'gif'])
	} else if formats.is_str() {
		v([formats.s, 'hd', 'sd', 'gif'])
	} else {
		formats
	}
}

// gif_items is items() with the methods of a class.
fn (mut x Redgifs) gif_items(mut s GifSite) ! {
	metadata := s.metadata()!

	s.gifs(fn [mut x, metadata] (gif Value) ! {
		mut gifs := [gif]
		mut enum_ := 0
		gallery := gif.get('gallery')
		if gallery.truthy() {
			gifs = x.api.gallery(gallery.to_str()!)!.at('gifs')!.iter()!
			enum_ = 1
		}
		cnt := gifs.len

		gif.update(metadata)
		gif.set('count', cnt)
		gif.set('date', dt.parse_ts(gif.get('createDate')))
		x.yield_directory(gif)!

		for i, file in gifs {
			formats := x.formats_of(file)
			file.set('_fallback', formats)
			url := formats.next() or {
				value.stopped(err)!
				x.log.warning("Skipping '${file.at('id')!}' (format not available)")
				continue
			}

			file.set('num', enum_ + i)
			file.set('count', cnt)
			x.yield_url(url.str(), file)!
		}
	})!
}

// formats_of is a generator of the URLs of a gif in the chosen formats. Each one also sets the filename
// and extension of the gif.
fn (x &Redgifs) formats_of(gif Value) Value {
	formats := x.formats
	mut i := 0
	return value.iterator('generator', fn [gif, formats, mut i] () !Value {
		urls := gif.at('urls')!
		names := formats.iter()!
		for i < names.len {
			format := names[i].str()
			i++
			if urls.get(format).truthy() {
				url := urls.get(format).str().replace_once('//thumbs2.', '//thumbs3.')
				text.nameext_from_url(url, gif)
				return v(url)
			}
		}
		return value.stop_iteration()
	})
}

fn (mut x Redgifs) skip_posts(num int) !int {
	pages := num / x.per_page
	x.page_start += pages
	return pages * x.per_page
}

fn (mut x Redgifs) metadata() !Value {
	return new_dict()
}

// RedgifsUser is for redgifs user profiles.
struct RedgifsUser {
	Redgifs
}

fn (mut x RedgifsUser) items() ! {
	x.gif_items(mut x)!
}

fn (mut x RedgifsUser) metadata() !Value {
	return v({
		'userName': x.key
	})
}

fn (mut x RedgifsUser) gifs(emit Emit) ! {
	params := text.parse_query(x.group(1))
	pnum := params.get('page')
	if pnum.truthy() {
		params.set('page', text.parse_int(pnum))
	}
	type_ := params.get('type')
	if type_.truthy() {
		params.set('type', text.lower(value.slice(type_.str(), 0, 1)))
	}
	if !params.has('order') {
		params.set('order', 'new')
	}
	x.api.user(x.key, params, emit)!
}

// RedgifsCollection is for an individual user collection.
struct RedgifsCollection {
	Redgifs
mut:
	collection_id string
}

fn (mut x RedgifsCollection) setup() ! {
	x.Redgifs.setup()!
	x.collection_id = x.group(1)
}

fn (mut x RedgifsCollection) items() ! {
	x.gif_items(mut x)!
}

fn (mut x RedgifsCollection) metadata() !Value {
	collection := x.api.collection_info(x.key, x.collection_id)!
	collection.set('userName', x.key)
	return value.dict({
		'collection': collection
	})
}

fn (mut x RedgifsCollection) gifs(emit Emit) ! {
	x.api.collection(x.key, x.collection_id, emit)!
}

// RedgifsCollections is for redgifs user collections.
struct RedgifsCollections {
	Redgifs
}

fn (mut x RedgifsCollections) items() ! {
	base := '${x.root}/users/${x.key}/collections/'
	x.api.collections(x.key, fn [mut x, base] (collection Value) ! {
		url := base + collection.at('folderId')!.to_str()!
		collection.set('_extractor', 'RedgifsCollectionExtractor')
		x.yield_queue(url, collection)!
	})!
}

// RedgifsNiches is for redgifs niches.
struct RedgifsNiches {
	Redgifs
mut:
	query string
}

fn (mut x RedgifsNiches) setup() ! {
	x.Redgifs.setup()!
	x.query = x.group(1)
}

fn (mut x RedgifsNiches) items() ! {
	x.gif_items(mut x)!
}

fn (mut x RedgifsNiches) gifs(emit Emit) ! {
	order := text.parse_query(x.query).get('order')
	x.api.niches(x.key, order.or_(v('new')).str(), emit)!
}

// RedgifsSearch is for redgifs search results.
struct RedgifsSearch {
	Redgifs
mut:
	search bool // whether the URL is one of /search, and not of /gifs or /browse
	params Value
}

fn (mut x RedgifsSearch) items() ! {
	x.gif_items(mut x)!
}

fn (mut x RedgifsSearch) metadata() !Value {
	x.search = x.has_group(1)

	params := text.parse_query(x.group(2))
	x.params = params
	if x.has_group(0) {
		params.set('tags', text.unquote(x.group(0)))
	}

	return value.dict({
		'search': params.get('query').or_(params.get('tags')).or_(params.get('order')).or_(v('trending'))
	})
}

fn (mut x RedgifsSearch) gifs(emit Emit) ! {
	if !x.search {
		x.api.gifs_search(x.params, emit)!
	} else {
		x.api.search_gifs(x.params, emit)!
	}
}

// RedgifsImage is for individual gifs from redgifs.com.
struct RedgifsImage {
	Redgifs
}

fn (mut x RedgifsImage) items() ! {
	x.gif_items(mut x)!
}

fn (mut x RedgifsImage) gifs(emit Emit) ! {
	emit(x.api.gif(x.key)!)!
}

const api_root = 'https://api.redgifs.com'

// RedgifsAPI is the interface to https://api.redgifs.com/docs/index.html
@[heap]
struct RedgifsAPI {
	headers Value
mut:
	extractor &Redgifs
}

fn new_api(mut x Redgifs) &RedgifsAPI {
	return &RedgifsAPI{
		extractor: x.redgifs()
		headers:   value.dict({
			'Accept':        v('application/json, text/plain, */*')
			'Referer':       v(x.root + '/')
			'Authorization': value.none_
			'Origin':        v(x.root)
		})
	}
}

fn (mut a RedgifsAPI) gif(gif_id string) !Value {
	endpoint := '/v2/gifs/' + text.lower(gif_id)
	return a.call(endpoint, value.none_)!.at('gif')!
}

fn (mut a RedgifsAPI) gallery(gallery_id string) !Value {
	endpoint := '/v2/gallery/' + gallery_id
	return a.call(endpoint, value.none_)!
}

fn (mut a RedgifsAPI) user(user string, params Value, emit Emit) ! {
	endpoint := '/v2/users/${text.lower(user)}/search'
	a.pagination(endpoint, params, 'gifs', emit)!
}

fn (mut a RedgifsAPI) collection(user string, collection_id string, emit Emit) ! {
	endpoint := '/v2/users/${user}/collections/${collection_id}/gifs'
	a.pagination(endpoint, new_dict(), 'gifs', emit)!
}

fn (mut a RedgifsAPI) collection_info(user string, collection_id string) !Value {
	endpoint := '/v2/users/${user}/collections/${collection_id}'
	return a.call(endpoint, value.none_)!
}

fn (mut a RedgifsAPI) collections(user string, emit Emit) ! {
	endpoint := '/v2/users/${user}/collections'
	a.pagination(endpoint, new_dict(), 'collections', emit)!
}

fn (mut a RedgifsAPI) niches(niche string, order string, emit Emit) ! {
	endpoint := '/v2/niches/${niche}/gifs'
	params := value.dict({
		'count': v(30)
		'order': v(order)
	})
	a.pagination(endpoint, params, 'gifs', emit)!
}

fn (mut a RedgifsAPI) gifs_search(params Value, emit Emit) ! {
	endpoint := '/v2/gifs/search'
	params.set('search_text', params.pop('tags'))
	a.pagination(endpoint, params, 'gifs', emit)!
}

fn (mut a RedgifsAPI) search_gifs(params Value, emit Emit) ! {
	endpoint := '/v2/search/gifs'
	a.pagination(endpoint, params, 'gifs', emit)!
}

fn (mut a RedgifsAPI) call(endpoint string, params Value) !Value {
	url := api_root + endpoint
	a.headers.set('Authorization', a.extractor.cache('redgifs._auth', fn [mut a] () !Value {
		return a.auth()!
	}, exp: 600)!)
	return a.extractor.request_json(url, params: params, headers: a.headers) or {
		exc := exception.get(err) or { return err }
		if !exc.kind.is_a(.http) {
			return err
		}
		if isnil(exc.response) {
			return value.new_error('AttributeError', "'NoneType' object has no attribute 'text'")
		}
		body := exc.response.text()
		a.extractor.log.debug(body)

		mut msg := 'API request failed'
		mut reason := text.extr(body, '"message":"', '"')
		if reason == '' {
			reason = text.extr(body, '"description":"', '"')
		}
		if reason != '' {
			msg = '${msg} ("${reason}")'
		}
		return exception.abort(msg)
	}
}

fn (mut a RedgifsAPI) pagination(endpoint string, params Value, key string, emit Emit) ! {
	if !params.has('page') {
		params.set('page', a.extractor.page_start)
	}
	params.set('count', a.extractor.per_page)

	for {
		data := a.call(endpoint, params)!
		for item in data.at(key)!.iter()! {
			emit(item)!
		}

		page := params.at('page')!
		if page.compare(data.at('pages')!)! >= 0 {
			return
		}
		params.set('page', page.int() + 1)
	}
}

fn (mut a RedgifsAPI) auth() !Value {
	// https://github.com/Redgifs/api/wiki/Temporary-tokens
	url := api_root + '/v2/auth/temporary'
	a.headers.set('Authorization', value.none_)
	return v('Bearer ' + a.extractor.request_json(url, headers: a.headers)!.at('token')!.to_str()!)
}
