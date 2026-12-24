// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://s3nd.pics/
module s3ndpics

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?s3nd\.pics'

// site is what the classes have in common.
const site = Class{
	category:      's3ndpics'
	directory_fmt: ['{category}', '{user[username]}', '{date} {title:?/ /}({id})']
	filename_fmt:  '{num:>02}.{extension}'
	archive_fmt:   '{id}_{num}'
	root:          'https://s3nd.pics'
}

pub const classes = [
	Class{
		...site
		name:        'S3ndpicsPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/post/([0-9a-f]+)'
		example:     'https://s3nd.pics/post/0123456789abcdef01234567'
		new:         fn () Site {
			return &S3ndpicsPost{}
		}
	},
	Class{
		...site
		name:        'S3ndpicsUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/user/(\w+)'
		example:     'https://s3nd.pics/user/USER'
		new:         fn () Site {
			return &S3ndpicsUser{}
		}
	},
	Class{
		...site
		name:        'S3ndpicsSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search/?\?([^#]+)'
		example:     'https://s3nd.pics/search?QUERY'
		new:         fn () Site {
			return &S3ndpicsSearch{}
		}
	},
]

const root_api = 'https://s3nd.pics/api'

// S3ndpics is the base of the s3ndpics extractors.
struct S3ndpics {
	extractor.Extractor
}

// PostSite is a site whose items() is post_items().
interface PostSite {
	Site
mut:
	posts(emit Emit) !
}

// post_items is S3ndpicsExtractor.items().
fn post_items(mut s PostSite) ! {
	mut x := s.base()
	base := 'https://s3.s3nd.pics/s3nd-pics/'

	s.posts(fn [mut x, base] (post Value) ! {
		post.set('id', post.pop('_id'))
		post.set('user', post.pop('userId'))
		post.set('date', dt.parse_iso(post.at('createdAt')!))
		post.set('date_updated', dt.parse_iso(post.at('updatedAt')!))

		files := if post.has('files') { post.pop('files') } else { value.new_list() }
		if files.is_none() {
			return value.new_error('TypeError', "object of type 'NoneType' has no len()")
		}
		post.set('count', files.len())

		x.yield_directory(post)!
		for i, file in files.iter()! {
			post.set('num', i + 1)
			post.set('type', file.at('type')!)
			path := file.at('url')!.str()
			text.nameext_from_url(path, post)
			x.yield_url(base + path, post)!
		}
	})!
}

fn (mut x S3ndpics) pagination(url string, params Value, emit Emit) ! {
	mut page := 1
	params.set('page', page)

	for {
		data := x.request_json(url, params: params)!

		x.kwdict.set('total', data.at('pagination', 'total')!)
		for post in data.at('posts')!.iter()! {
			emit(post)!
		}

		if v(page).compare(data.at('pagination', 'pages')!)! >= 0 {
			return
		}
		page++
		params.set('page', page)
	}
}

struct S3ndpicsPost {
	S3ndpics
}

fn (mut x S3ndpicsPost) items() ! {
	post_items(mut x)!
}

fn (mut x S3ndpicsPost) posts(emit Emit) ! {
	url := '${root_api}/posts/${x.group(0)}'
	emit(x.request_json(url)!.at('post')!)!
}

struct S3ndpicsUser {
	S3ndpics
}

fn (mut x S3ndpicsUser) items() ! {
	post_items(mut x)!
}

fn (mut x S3ndpicsUser) posts(emit Emit) ! {
	user := x.request_json('${root_api}/users/username/${x.group(0)}')!.at('user')!
	x.kwdict.set('user', user)

	params := value.dict({
		'userId': user.at('_id')!
		'limit':  v('12')
		'sortBy': v('newest')
	})
	x.pagination(root_api + '/posts', params, emit)!
}

struct S3ndpicsSearch {
	S3ndpics
}

fn (mut x S3ndpicsSearch) items() ! {
	post_items(mut x)!
}

fn (mut x S3ndpicsSearch) posts(emit Emit) ! {
	params := text.parse_query(x.group(0))
	params.setdefault('limit', '20')
	x.kwdict.set('search_tags', params.get('tag').or_(params.get('tags')).or_(params.get('q')))
	x.pagination(root_api + '/posts', params, emit)!
}
