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
	total      Value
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

	mut post := new_dict()
	if data := util.json_loads(text.unescape(text.extr(page, 'data-page="', '"'))) {
		post = data.at('props', 'post') or {
			if value.error_name(err) != 'KeyError' {
				return err
			}
			return exception.auth_required(['password'],
				resource: 'gallery'
				message:  'This post has been password protected.'
			)
		}
	} else {
		if page.contains('<title>Not Found</title>') {
			return exception.not_found('gallery')
		}
		x.log.error('Failed to load gallery data')
	}

	x.files = if post.has('files') { post.pop('files') } else { new_list() }
	x.total = post.get_or('files_total', 0)
	post.set('gallery_id', x.gallery_id)
	tags := new_list()
	for tag in post.get_or('tags', new_list()).iter()! {
		tags.push(tag.at('name')!)
	}
	post.set('tags', tags)

	return post
}

fn (mut x ImagechestGallery) metadata_api() !Value {
	post := x.api.post(x.gallery_id)!

	post.set('date', dt.parse_iso(post.at('created')!))
	for img in post.at('images')!.iter()! {
		img.set('date', dt.parse_iso(img.at('created')!))
	}

	post.set('gallery_id', x.gallery_id)
	x.total = if post.has('image_count') { post.pop('image_count') } else { v(0) }
	x.files = post.pop('images')

	return post
}

fn (mut x ImagechestGallery) images(page string, emit Emit) ! {
	if x.files.is_none() {
		return value.new_error('TypeError', "object of type 'NoneType' has no len()")
	}
	paginate := v(x.files.len()).compare(x.total)! < 0

	images := value.collect(fn [mut x, paginate] (emit Emit) ! {
		add := fn [emit] (file Value) ! {
			emit(extractor.image(file.at('link')!.str(), file))!
		}
		if paginate {
			x.pagination(add)!
		} else {
			for file in x.files.iter()! {
				add(file)!
			}
		}
	}) or {
		// upstream wants to log the error, but its extractors have no such method
		return value.new_error('AttributeError', "'${x.name}' object has no attribute 'traceback'")
	}
	for image in images {
		emit(image)!
	}
}

fn (mut x ImagechestGallery) pagination(emit Emit) ! {
	url := '${x.root}/p/${x.gallery_id}/files'
	mut num := 2
	params := value.dict({
		'page': v(num)
	})
	per_page := 40

	for file in x.files.iter()! {
		emit(file)!
	}
	for {
		data := x.request_json(url, params: params)!

		for file in data.at('files')!.iter()! {
			emit(file)!
		}

		if data.at('page')!.int() * per_page >= data.at('total')!.int() {
			break
		}
		num++
		params.set('page', num)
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
			data := response.json() or { value.none_ }
			msg := data.at('message') or {
				// upstream wants to log the error, but its class for the API has no logger
				return value.new_error('AttributeError', "'ImagechestAPI' object has no attribute 'log'")
			}
			return exception.abort('"${msg}"')
		}
	}
	return value.none_
}
