// Copyright 2022-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://twibooru.org/
module twibooru

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.text
import gallery_dl.value { Emit, Value, dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?twibooru\.org'

// site is what the classes have in common.
const site = Class{
	category:         'twibooru'
	basecategory:     'philomena'
	filename_fmt:     '{id}_{filename}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://twibooru.org'
	request_interval: '6.0-6.1'
}

pub const classes = [
	Class{
		...site
		name:             'TwibooruPostExtractor'
		subcategory:      'post'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'/(\d+)'
		example:          'https://twibooru.org/12345'
		new:              fn () Site {
			return &TwibooruPost{}
		}
	},
	Class{
		...site
		name:          'TwibooruSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + r'/(?:search/?\?([^#]+)|tags/([^/?#]+))'
		example:       'https://twibooru.org/search?q=TAG'
		new:           fn () Site {
			return &TwibooruSearch{}
		}
	},
	Class{
		...site
		name:          'TwibooruGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', 'galleries', '{gallery[id]} {gallery[title]}']
		pattern:       base_pattern + r'/galleries/(\d+)'
		example:       'https://twibooru.org/galleries/12345'
		new:           fn () Site {
			return &TwibooruGallery{}
		}
	},
]

struct TwibooruExtractor {
	booru.BooruExtractor
mut:
	api      &TwibooruAPI = unsafe { nil }
	svg      bool
	comments bool
}

fn (mut x TwibooruExtractor) init() ! {
	x.page_start = 1
	x.per_page = 50
	x.api = &TwibooruAPI{
		extractor: unsafe { &x }
	}
	x.comments = x.config('comments', v(false)).truthy()
	x.svg = x.config('svg', v(true)).truthy()
}

fn (mut x TwibooruExtractor) file_url(post Value) !Value {
	if x.svg && post.at('format')! == v('svg') {
		name, _, _ := text.rpartition(post.at('view_url')!.as_str('rpartition')!, '.')
		return v(name + '.svg')
	}
	return post.at('view_url')!
}

fn (mut x TwibooruExtractor) prepare(post Value) ! {
	post.set('date', dt.parse_iso(post.at('created_at')!))

	if x.comments {
		post.set('comments', if post.get('comment_count').truthy() {
			x.api.comments(post.at('id')!.str())!
		} else {
			new_list()
		})
	}

	if post.has('name') {
		name, sep, rest := text.rpartition(post.get('name').as_str('rpartition')!, '.')
		post.set('filename', if sep != '' { name } else { rest })
	}
}

// TwibooruPost extracts single twibooru posts.
struct TwibooruPost {
	TwibooruExtractor
}

fn (mut x TwibooruPost) items() ! {
	booru.items(mut x)!
}

fn (mut x TwibooruPost) posts(emit Emit) ! {
	emit(x.api.post(x.group(0))!)!
}

// TwibooruSearch extracts twibooru search results.
struct TwibooruSearch {
	TwibooruExtractor
mut:
	params Value
}

fn (mut x TwibooruSearch) setup() ! {
	if x.group(1) != '' {
		mut q := x.group(1).replace('+', ' ')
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
		x.params = text.parse_query(x.group(0))
	}
}

fn (mut x TwibooruSearch) items() ! {
	booru.items(mut x)!
}

fn (mut x TwibooruSearch) metadata() !Value {
	return dict({
		'search_tags': x.params.get_or('q', '')
	})
}

fn (mut x TwibooruSearch) posts(emit Emit) ! {
	x.api.search(x.params, emit)!
}

// TwibooruGallery extracts twibooru galleries.
struct TwibooruGallery {
	TwibooruExtractor
}

fn (mut x TwibooruGallery) items() ! {
	booru.items(mut x)!
}

fn (mut x TwibooruGallery) metadata() !Value {
	return dict({
		'gallery': x.api.gallery(x.group(0))!
	})
}

fn (mut x TwibooruGallery) posts(emit Emit) ! {
	gallery_id := 'gallery_id:' + x.group(0)
	params := dict({
		'sd': v('desc')
		'sf': v(gallery_id)
		'q':  v(gallery_id)
	})
	x.api.search(params, emit)!
}

// TwibooruAPI is an interface for the Twibooru API.
//
// https://twibooru.org/pages/api
@[heap]
struct TwibooruAPI {
	root string = 'https://twibooru.org/api'
mut:
	extractor &TwibooruExtractor
}

fn (mut a TwibooruAPI) comments(post_id string) !Value {
	endpoint := '/v3/posts/${post_id}/comments'
	return a.call(endpoint, value.none_)!
}

fn (mut a TwibooruAPI) gallery(gallery_id string) !Value {
	endpoint := '/v3/galleries/' + gallery_id
	return a.call(endpoint, value.none_)!.at('gallery')!
}

fn (mut a TwibooruAPI) post(post_id string) !Value {
	endpoint := '/v3/posts/' + post_id
	return a.call(endpoint, value.none_)!.at('post')!
}

fn (mut a TwibooruAPI) search(params Value, emit Emit) ! {
	endpoint := '/v3/search/posts'
	a.pagination(endpoint, params, emit)!
}

fn (mut a TwibooruAPI) call(endpoint string, params Value) !Value {
	url := a.root + endpoint

	response := a.extractor.request(url, params: params, fatal: .none_)!

	if response.status < 400 {
		return response.json()!
	}

	if response.status == 429 {
		// Upstream wants to wait until the time in the header X-RL-Reset here, and to try again, but
		// calls a function to parse it that this class does not have.
		return value.new_error('AttributeError',
			"'TwibooruAPI' object has no attribute 'parse_datetime_iso'")
	}

	// error
	a.extractor.log.debug(response.content()!.bytestr())
	return exception.http_error('', response)
}

fn (mut a TwibooruAPI) pagination(endpoint string, params Value, emit Emit) ! {
	mut extr := a.extractor

	api_key := extr.config('api-key')
	if api_key.truthy() {
		params.set('key', api_key)
	}

	filter_id := extr.config('filter')
	if filter_id.truthy() {
		params.set('filter_id', filter_id)
	} else if !api_key.truthy() {
		params.set('filter_id', '2')
	}

	mut page := extr.page_start
	params.set('page', page)
	params.set('per_page', extr.per_page)

	for {
		posts := a.call(endpoint, params)!.at('posts')!
		for post in posts.iter()! {
			emit(post)!
		}

		if posts.len() < extr.per_page {
			return
		}
		page++
		params.set('page', page)
	}
}
