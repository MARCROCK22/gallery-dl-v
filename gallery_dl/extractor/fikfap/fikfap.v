// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fikfap.com/
module fikfap

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?fikfap\.com'

// site is what the classes have in common.
const site = Class{
	category:      'fikfap'
	directory_fmt: ['{category}', '{author[username]}']
	filename_fmt:  '{postId} {label[:240]}.{extension}'
	archive_fmt:   '{postId}'
	root:          'https://fikfap.com'
}

pub const classes = [
	Class{
		...site
		name:        'FikfapPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(?:user/[^/?#]+/)?post/(\d+)'
		example:     'https://fikfap.com/user/USER/post/12345'
		new:         fn () Site {
			return &FikfapPost{}
		}
	},
	Class{
		...site
		name:        'FikfapUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/user/([^/?#]+)'
		example:     'https://fikfap.com/user/USER'
		new:         fn () Site {
			return &FikfapUser{}
		}
	},
	Class{
		...site
		name:          'FikfapHashtagExtractor'
		subcategory:   'hashtag'
		directory_fmt: ['{category}', '{hashtag}']
		pattern:       base_pattern + '/hash/([^/?#]+)'
		example:       'https://fikfap.com/hash/HASH'
		new:           fn () Site {
			return &FikfapHashtag{}
		}
	},
]

const root_api = 'https://api.fikfap.com'

// Fikfap is the base of the fikfap extractors.
struct Fikfap {
	extractor.Extractor
}

// PostsSite is a site whose items() is post_items().
interface PostsSite {
	Site
mut:
	posts(emit Emit) !
}

// post_items is FikfapExtractor.items().
fn post_items(mut s PostsSite) ! {
	mut x := s.base()
	headers := value.dict({
		'Referer':        v(x.root + '/')
		'Origin':         v(x.root)
		'Sec-Fetch-Dest': v('empty')
		'Sec-Fetch-Mode': v('cors')
		'Sec-Fetch-Site': v('cross-site')
	})

	s.posts(fn [mut x, headers] (post Value) ! {
		original := post.get('videoFileOriginalUrl')
		stream := post.get('videoStreamUrl')
		mut url := ''
		if original.truthy() {
			url = original.str()
			post.set('extension', text.ext_from_url(url))
		} else if stream.truthy() {
			url = 'ytdl:' + stream.str()
			post.set('extension', 'mp4')
			post.set('_ytdl_manifest', 'hls')
			post.set('_ytdl_manifest_headers', headers)
		} else {
			x.log.warning('${post.at('postId')!}: No video available')
			return
		}

		post.set('date', dt.parse_iso(post.at('createdAt')!))
		post.set('date_updated', dt.parse_iso(post.at('updatedAt')!))
		tags := value.new_list()
		for tag in post.at('hashtags')!.iter()! {
			tags.push(tag.at('label')!)
		}
		post.set('tags', tags)
		post.set('filename', post.at('label')!)

		x.yield_directory(post)!
		x.yield_url(url, post)!
	})!
}

fn (mut x Fikfap) request_api(url string, params Value) !Value {
	return x.request_json(url,
		params:  params
		headers: {
			'Referer':                 x.root + '/'
			'Authorization-Anonymous': '2527cc30-c3c5-41be-b8bb-104b6ea7a206'
			'IsLoggedIn':              'false'
			'IsPWA':                   'false'
			'Origin':                  x.root
			'Sec-Fetch-Dest':          'empty'
			'Sec-Fetch-Mode':          'cors'
			'Sec-Fetch-Site':          'same-site'
		}
	)!
}

// pagination is the loop of the two extractors with more than one post.
fn (mut x Fikfap) pagination(url string, emit Emit) ! {
	params := value.dict({
		'amount': v('21')
	})

	for {
		data := x.request_api(url, params)!

		for post in data.iter()! {
			emit(post)!
		}

		if data.len() < 21 {
			return
		}
		params.set('afterId', data.idx(-1)!.at('postId')!)
	}
}

struct FikfapPost {
	Fikfap
}

fn (mut x FikfapPost) items() ! {
	post_items(mut x)!
}

fn (mut x FikfapPost) posts(emit Emit) ! {
	pid := x.group(0)

	url := '${root_api}/posts/${pid}'
	post := x.request_api(url, value.none_)!

	if post.at('postId')! == v(pid).to_int()! {
		emit(post)!
		return
	}
	return exception.not_found('post')
}

struct FikfapUser {
	Fikfap
}

fn (mut x FikfapUser) items() ! {
	post_items(mut x)!
}

fn (mut x FikfapUser) posts(emit Emit) ! {
	x.pagination('${root_api}/profile/username/${x.group(0)}/posts', emit)!
}

struct FikfapHashtag {
	Fikfap
}

fn (mut x FikfapHashtag) items() ! {
	post_items(mut x)!
}

fn (mut x FikfapHashtag) posts(emit Emit) ! {
	hashtag := x.group(0)
	x.kwdict.set('hashtag', hashtag)
	x.pagination('${root_api}/hashtags/label/${hashtag}/posts', emit)!
}
