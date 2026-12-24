// Copyright 2023-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for szurubooru instances
module szurubooru

import gallery_dl.dt
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.extractor.booru
import gallery_dl.http
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

const family = extractor.new_family('szurubooru', [
	Instance{
		category: 'bcbnsfw'
		root:     'https://booru.bcbnsfw.space'
		pattern:  r'booru\.bcbnsfw\.space'
		info:     dict({
			'query-all': v('*')
		})
	},
	Instance{
		category: 'snootbooru'
		root:     'https://snootbooru.com'
		pattern:  r'snootbooru\.com'
	},
	Instance{
		category: 'visuabusters'
		root:     'https://www.visuabusters.com/booru'
		pattern:  r'(?:www\.)?visuabusters\.com/booru'
	},
	Instance{
		category: 'ricardoadacor'
		root:     'https://ricardo.adacor.org'
		pattern:  r'ricardo\.adacor\.org'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'szurubooru'
	filename_fmt: '{id}_{version}_{checksumMD5}.{extension}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'SzurubooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}_{version}'
		pattern:       '/posts(?:/query=([^/?#]*))?'
		example:       'https://booru.bcbnsfw.space/posts/query=TAG'
		new:           fn () Site {
			return &SzurubooruTag{}
		}
	},
	Class{
		...site
		name:        'SzurubooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}_{version}'
		pattern:     r'/post/(\d+)'
		example:     'https://booru.bcbnsfw.space/post/12345'
		new:         fn () Site {
			return &SzurubooruPost{}
		}
	},
]

struct Szurubooru {
	booru.BooruExtractor
}

fn (mut x Szurubooru) init() ! {
	username := x.config('username')
	if username.truthy() {
		x.log.debug("Using HTTP Basic Auth for account '${username}'")
		authorization := util.basic_auth(username.str(), x.config('token').str(), 'Token')
		x.session.auth = fn [authorization] (mut req http.Prepared) ! {
			req.headers.set('Authorization', authorization)
		}
	}
}

fn (mut x Szurubooru) api_request(endpoint string, params Value) !Value {
	url := '${x.root}/api${endpoint}'
	return x.request_json(url,
		headers: {
			'Accept':       'application/json'
			'Content-Type': 'application/json'
		}
		params:  params
	)!
}

fn (mut x Szurubooru) pagination(endpoint string, params Value, emit Emit) ! {
	mut offset := 0
	params.set('offset', offset)
	params.set('limit', x.per_page)

	for {
		data := x.api_request(endpoint, params)!
		results := data.at('results')!

		for post in results.iter()! {
			emit(post)!
		}

		if results.len() < x.per_page {
			return
		}
		offset += results.len()
		params.set('offset', offset)
	}
}

fn (mut x Szurubooru) file_url(post Value) !Value {
	url := post.at('contentUrl')!.as_str('startswith')!
	return v(if url.starts_with('http') { url } else { '${x.root}/${url}' })
}

fn (mut x Szurubooru) prepare(post Value) ! {
	post.set('date', dt.parse_iso(post.at('creationTime')!))

	mut tags := []Value{}
	tags_categories := new_dict()
	for tag in post.at('tags')!.iter()! {
		_, _, tag_type := text.rpartition(tag.at('category')!.as_str('rpartition')!, '_')
		tag_name := tag.at('names')!.idx(0)!
		tags_categories.setdefault(tag_type, new_list()).push(tag_name)
		tags << tag_name
	}

	post.set('tags', tags)
	for category, names in tags_categories.items() {
		post.set('tags_' + category, names)
	}
}

struct SzurubooruTag {
	Szurubooru
mut:
	query string
}

fn (mut x SzurubooruTag) items() ! {
	booru.items(mut x)!
}

fn (mut x SzurubooruTag) metadata() !Value {
	x.query = text.unquote(x.group(-1).replace('+', ' '))
	return dict({
		'search_tags': v(x.query)
	})
}

fn (mut x SzurubooruTag) posts(emit Emit) ! {
	query := if text.strip(x.query) != '' {
		v(x.query)
	} else {
		x.config_instance('query-all')
	}

	x.pagination('/posts/', dict({
		'query': query
	}), emit)!
}

struct SzurubooruPost {
	Szurubooru
}

fn (mut x SzurubooruPost) items() ! {
	booru.items(mut x)!
}

fn (mut x SzurubooruPost) posts(emit Emit) ! {
	emit(x.api_request('/post/' + x.group(-1), value.none_)!)!
}
