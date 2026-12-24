// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Philomena sites
module philomena

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.extractor.booru
import gallery_dl.text
import gallery_dl.value { Emit, Value, collect, dict, new_dict, v }

const family = extractor.new_family('philomena', [
	Instance{
		category: 'derpibooru'
		root:     'https://derpibooru.org'
		pattern:  r'(?:www\.)?derpibooru\.org'
		info:     dict({
			'filter_id': v('56027')
		})
	},
	Instance{
		category: 'ponybooru'
		root:     'https://ponybooru.org'
		pattern:  r'(?:www\.)?ponybooru\.org'
		info:     dict({
			'filter_id': v('3')
		})
	},
	Instance{
		category: 'furbooru'
		root:     'https://furbooru.org'
		pattern:  r'furbooru\.org'
		info:     dict({
			'filter_id': v('2')
		})
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:     'philomena'
	archive_fmt:      '{id}'
	request_interval: '0.5-1.5'
	family:           family
}

pub const classes = [
	Class{
		...site
		name:        'PhilomenaPostExtractor'
		subcategory: 'post'
		pattern:     r'/(?:images/)?(\d+)'
		example:     'https://derpibooru.org/images/12345'
		new:         fn () Site {
			return &PhilomenaPost{}
		}
	},
	Class{
		...site
		name:          'PhilomenaSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       r'/(?:search/?\?([^#]+)|tags/([^/?#]+))'
		example:       'https://derpibooru.org/search?q=QUERY'
		new:           fn () Site {
			return &PhilomenaSearch{}
		}
	},
	Class{
		...site
		name:          'PhilomenaGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', 'galleries', '{gallery[id]} {gallery[title]}']
		pattern:       r'/galleries/(\d+)'
		example:       'https://derpibooru.org/galleries/12345'
		new:           fn () Site {
			return &PhilomenaGallery{}
		}
	},
]

struct PhilomenaExtractor {
	booru.BooruExtractor
mut:
	api      &PhilomenaAPI = unsafe { nil }
	svg      bool
	comments bool
}

fn (mut x PhilomenaExtractor) init() ! {
	x.page_start = 1
	x.per_page = 50
	x.api = &PhilomenaAPI{
		extractor: unsafe { &x }
		root:      x.root + '/api'
	}
	x.svg = x.config('svg', v(true)).truthy()
	x.comments = x.config('comments', v(false)).truthy()
}

fn (mut x PhilomenaExtractor) file_url(post Value) !Value {
	url := post.at('representations', 'full') or { post.at('view_url')! }

	if x.svg && post.at('format')! == v('svg') {
		name, _, _ := text.rpartition(url.as_str('rpartition')!, '.')
		return v(name + '.svg')
	}
	return url
}

fn (mut x PhilomenaExtractor) prepare(post Value) ! {
	created_at := post.at('created_at')!
	if !created_at.is_str() {
		return value.new_error('TypeError', "'${created_at.type_name()}' object is not subscriptable")
	}
	post.set('date', dt.parse_iso(value.slice(created_at.s, 0, 19)))

	if x.comments {
		post.set('comments', if post.get('comment_count').truthy() {
			x.api.comments(post.at('id')!.str())!
		} else {
			[]Value{}
		})
	}
}

// PhilomenaPost extracts single posts on a Philomena booru.
struct PhilomenaPost {
	PhilomenaExtractor
}

fn (mut x PhilomenaPost) items() ! {
	booru.items(mut x)!
}

fn (mut x PhilomenaPost) posts(emit Emit) ! {
	emit(x.api.image(x.group(-1))!)!
}

// PhilomenaSearch extracts Philomena search results.
struct PhilomenaSearch {
	PhilomenaExtractor
mut:
	params Value
}

fn (mut x PhilomenaSearch) setup() ! {
	if x.group(-1) != '' {
		mut q := x.group(-1).replace('+', ' ')
		for old, new in {
			'-colon-':   ':'
			'-dash-':    '-'
			'-dot-':     '.'
			'-plus-':    '+'
			'-fwslash-': '/'
			'-bwslash-': '\\'
		} {
			q = q.replace(old, new)
		}
		x.params = dict({
			'q': v(text.unquote(text.unquote(q)))
		})
	} else {
		x.params = text.parse_query(x.group(-2))
	}
}

fn (mut x PhilomenaSearch) items() ! {
	booru.items(mut x)!
}

fn (mut x PhilomenaSearch) metadata() !Value {
	return dict({
		'search_tags': x.params.get_or('q', '')
	})
}

fn (mut x PhilomenaSearch) posts(emit Emit) ! {
	x.api.search(x.params, emit)!
}

// PhilomenaGallery extracts Philomena galleries.
struct PhilomenaGallery {
	PhilomenaExtractor
}

fn (mut x PhilomenaGallery) items() ! {
	booru.items(mut x)!
}

fn (mut x PhilomenaGallery) metadata() !Value {
	gallery := x.api.gallery(x.group(-1)) or {
		return if value.error_name(err) == 'IndexError' {
			exception.not_found('gallery')
		} else {
			err
		}
	}
	return dict({
		'gallery': gallery
	})
}

fn (mut x PhilomenaGallery) posts(emit Emit) ! {
	gallery_id := 'gallery_id:' + x.group(-1)
	params := dict({
		'sd': v('desc')
		'sf': v(gallery_id)
		'q':  v(gallery_id)
	})
	x.api.search(params, emit)!
}

// PhilomenaAPI is an interface for the Philomena API.
//
// https://www.derpibooru.org/pages/api
@[heap]
struct PhilomenaAPI {
	root string
mut:
	extractor &PhilomenaExtractor
}

fn (mut a PhilomenaAPI) comments(image_id string) ![]Value {
	endpoint := '/v1/json/search/comments?q=image_id:' + image_id
	return collect(fn [mut a, endpoint] (emit Emit) ! {
		a.pagination(endpoint, new_dict(), 'comments', emit)!
	})!
}

fn (mut a PhilomenaAPI) gallery(gallery_id string) !Value {
	endpoint := '/v1/json/search/galleries'
	params := dict({
		'q': v('id:' + gallery_id)
	})
	return a.call(endpoint, params)!.at('galleries')!.idx(0)!
}

fn (mut a PhilomenaAPI) image(image_id string) !Value {
	endpoint := '/v1/json/images/' + image_id
	return a.call(endpoint, value.none_)!.at('image')!
}

fn (mut a PhilomenaAPI) search(params Value, emit Emit) ! {
	endpoint := '/v1/json/search/images'
	a.pagination(endpoint, params, 'images', emit)!
}

fn (mut a PhilomenaAPI) call(endpoint string, params Value) !Value {
	url := a.root + endpoint

	for {
		response := a.extractor.request(url, params: params, fatal: .none_)!

		if response.status < 400 {
			return response.json()!
		}

		if response.status == 429 {
			a.extractor.wait(seconds: 600)!
			continue
		}

		// error
		a.extractor.log.debug(response.content()!.bytestr())
		return exception.http_error('', response)
	}
	return value.none_
}

fn (mut a PhilomenaAPI) pagination(endpoint string, params Value, key string, emit Emit) ! {
	mut extr := a.extractor

	api_key := extr.config('api-key')
	if api_key.truthy() {
		params.set('key', api_key)
	}

	filter_id := extr.config('filter')
	if filter_id.truthy() {
		params.set('filter_id', filter_id)
	} else if !api_key.truthy() {
		params.set('filter_id', extr.config_instance('filter_id').or_(v('2')))
	}

	mut page := extr.page_start
	params.set('page', page)
	params.set('per_page', extr.per_page)

	for {
		items := a.call(endpoint, params)!.at(key)!
		for item in items.iter()! {
			emit(item)!
		}

		if items.len() < extr.per_page {
			return
		}
		page++
		params.set('page', page)
	}
}
