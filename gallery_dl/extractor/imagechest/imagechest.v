// Copyright 2020 Leonid "Bepis" Pavel
// Copyright 2023-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imgchest.com/
module imagechest

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?imgchest\.com'

// site is what the classes have in common.
const site = Class{
	category: 'imagechest'
	root:     'https://imgchest.com'
}

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'ImagechestGalleryExtractor'
		category: 'imagechest'
		root:     'https://imgchest.com'
		pattern:  base_pattern + '/p/([A-Za-z0-9]{11})'
		example:  'https://imgchest.com/p/abcdefghijk'
		new:      fn () Site {
			return &ImagechestGallery{}
		}
	},
	Class{
		...site
		name:        'ImagechestUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/u/([^/?#]+)'
		example:     'https://imgchest.com/u/USER'
		new:         fn () Site {
			return &ImagechestUser{}
		}
	},
]

struct ImagechestGallery {
	extractor.GalleryExtractor
mut:
	gallery_id string
	files      Value
	api        &ImagechestAPI = unsafe { nil }
}

fn (mut x ImagechestGallery) setup() ! {
	x.gallery_id = x.group(0)
	x.page_url = x.root + '/p/' + x.gallery_id
}

fn (mut x ImagechestGallery) init() ! {
	access_token := x.config('access-token')
	if access_token.truthy() {
		x.api = new_api(mut x.base(), access_token.str())
		x.page_url = ''
	}
}

fn (mut x ImagechestGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x ImagechestGallery) metadata(page string) !Value {
	if !isnil(x.api) {
		return x.metadata_api()!
	}

	post := page_post(page) or {
		if page.contains('<title>Not Found</title>') {
			return exception.not_found('gallery')
		}
		x.files = new_list()
		return new_dict()
	}

	x.files = if post.has('files') { post.pop('files') } else { new_list() }
	post.set('gallery_id', x.gallery_id)
	tags := new_list()
	for tag in post.at('tags')!.iter()! {
		tags.push(tag.at('name')!)
	}
	post.set('tags', tags)

	return post
}

fn page_post(page string) !Value {
	data := util.json_loads(text.unescape(text.extr(page, 'data-page="', '"')))!
	return data.at('props', 'post')!
}

fn (mut x ImagechestGallery) metadata_api() !Value {
	post := x.api.post(x.gallery_id)!

	post.set('date', dt.parse_iso(post.at('created')!))
	for img in post.at('images')!.iter()! {
		img.set('date', dt.parse_iso(img.at('created')!))
	}

	post.set('gallery_id', x.gallery_id)
	post.delete('image_count')
	x.files = post.pop('images')

	return post
}

fn (mut x ImagechestGallery) images(page string, emit Emit) ! {
	files := x.files.iter() or { return }
	mut images := []Value{}
	for file in files {
		link := file.at('link') or { return }
		images << extractor.image(link.str(), file)
	}
	for image in images {
		emit(image)!
	}
}

struct ImagechestUser {
	extractor.Extractor
}

fn (mut x ImagechestUser) items() ! {
	url := x.root + '/api/posts'
	mut num := 1
	params := value.dict({
		'page':     v(num)
		'sort':     v('new')
		'tag':      v('')
		'q':        v('')
		'username': v(text.unquote(x.group(0)))
		'nsfw':     v('true')
	})

	for {
		// a TypeError or KeyError
		data := x.request_json(url, params: params)!.at('data') or { return }

		if !data.truthy() {
			return
		}

		for gallery in data.iter()! {
			gallery.set('_extractor', 'ImagechestGalleryExtractor')
			x.yield_queue(gallery.at('link')!.str(), gallery)!
		}

		num++
		params.set('page', num)
	}
}

// ImagechestAPI is the interface for the Image Chest API.
//
// https://imgchest.com/docs/api/1.0/general/overview
@[heap]
struct ImagechestAPI {
	root    string = 'https://api.imgchest.com'
	headers map[string]string
mut:
	extractor &extractor.Extractor
}

fn new_api(mut x extractor.Extractor, access_token string) &ImagechestAPI {
	return &ImagechestAPI{
		extractor: x
		headers:   {
			'Authorization': 'Bearer ' + access_token
		}
	}
}

fn (mut a ImagechestAPI) file(file_id string) !Value {
	endpoint := '/v1/file/' + file_id
	return a.call(endpoint)!
}

fn (mut a ImagechestAPI) post(post_id string) !Value {
	endpoint := '/v1/post/' + post_id
	return a.call(endpoint)!
}

fn (mut a ImagechestAPI) user(username string) !Value {
	endpoint := '/v1/user/' + username
	return a.call(endpoint)!
}

fn (mut a ImagechestAPI) call(endpoint string) !Value {
	url := a.root + endpoint

	for {
		response := a.extractor.request(url,
			headers:         a.headers
			fatal:           .none_
			allow_redirects: false
		)!

		if response.status < 300 {
			return response.json()!.at('data')!
		} else if response.status < 400 {
			return exception.authentication('Invalid API access token')
		} else if response.status == 429 {
			a.extractor.wait(seconds: 600)!
		} else {
			a.extractor.log.debug(response.text())
			return exception.abort('API request failed')
		}
	}
	return value.none_
}
