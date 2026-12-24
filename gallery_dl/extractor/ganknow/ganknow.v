// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://ganknow.com/
module ganknow

import gallery_dl.dt
import gallery_dl.expr
import gallery_dl.extractor { Class, Extractor, RequestArgs, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, dict, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?ganknow\.com'

// site is what the classes have in common.
const site = Class{
	category:         'ganknow'
	directory_fmt:    ['{category}', '{user[nickname]}', '{post_id} {title}']
	filename_fmt:     '{num:>02}_{media_id}.{extension}'
	archive_fmt:      '{post_id}_{media_id}'
	root:             'https://ganknow.com'
	cookies_domain:   '.ganknow.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'GanknowPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/post/([0-9a-f-]+)'
		example:     'https://ganknow.com/post/01234567-89ab-cdef-0123-456789abcdef'
		new:         fn () Site {
			return &GanknowPost{}
		}
	},
	Class{
		...site
		name:        'GanknowUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?!post/)(?:u/)?([^/?#]+)(?:\?([^#]+))?'
		example:     'https://ganknow.com/USER'
		new:         fn () Site {
			return &GanknowUser{}
		}
	},
]

// State is what upstream keeps in the class GanknowExtractor itself.
@[heap]
struct State {
mut:
	warned bool // about blurred previews
}

const state_ = &State{}

fn state() &State {
	return unsafe { state_ }
}

// GanknowSite is a site whose items() is ganknow_items().
interface GanknowSite {
	Site
mut:
	ganknow() &Ganknow
	// posts emits the posts.
	posts(emit Emit) !
}

struct Ganknow {
	extractor.Extractor
mut:
	api      &GankAPI = unsafe { nil }
	previews bool
}

fn (mut x Ganknow) ganknow() &Ganknow {
	return unsafe { &x }
}

fn (mut x Ganknow) init() ! {
	x.api = new_api(mut x.base())
	x.previews = x.config('previews', v(true)).truthy()
}

// ganknow_items is GanknowExtractor.items().
fn ganknow_items(mut s GanknowSite) ! {
	mut x := s.ganknow()
	s.posts(fn [mut x] (post Value) ! {
		x.prepare_post(post)!
		files := x.extract_files(post)!
		post.set('count', files.len)

		x.yield_directory(post)!
		for i, file in files {
			num := i + 1
			post.set('num', num)
			url := file.at('url')!.str()
			post.update(file)
			text.nameext_from_url(url, post)
			if !post.get('extension').truthy() {
				post.set('filename', post.at('media_id')!)
				post.set('extension', if post.at('type')! == v('video') { 'mp4' } else { 'jpg' })
			}
			x.yield_url(url, post)!
		}
	})!
}

fn (mut x Ganknow) prepare_post(post Value) ! {
	post.set('post_id', post.at('id')!)
	post.set('post_url', '${x.root}/post/${post.at('id')!}')
	post.set('date', dt.parse_iso(post.at('createdAt')!))
	post.set('date_updated', dt.parse_iso(post.at('updatedAt')!))
	mut tags := []Value{}
	for tag in post.get('postTags').arr() {
		tags << tag.at('name')!
	}
	post.set('tags', tags)
	post.set('links', text.extract_urls(post.get('content').or_(v('')).str()))
}

fn (mut x Ganknow) extract_files(post Value) ![]Value {
	mut files := []Value{}

	for media in expr.sort_values(post.get('postMedia').arr(), value.func('key', fn (args []Value) !Value {
		return args[0].get('sort').or_(v(0))
	}), false)! {
		mut url := media.get('url').or_(media.get('thumbUrl'))
		mut preview := false

		if !url.truthy() {
			if x.previews {
				url = media.get('previewUrl').or_(media.get('blurUrl'))
				preview = true
				x.warn_preview()
			}
			if !url.truthy() {
				x.log.warning('${post.at('id')!}: No URL for media ${media.at('id')!}')
				continue
			}
		} else if media.get('type') == v('image') && url.str().contains('.googleusercontent.com/') {
			url = v(url.str() + '=s0')
		}

		files << dict({
			'url':           url
			'type':          media.at('type')!
			'media':         media
			'media_id':      media.at('id')!
			'media_url':     media.get('url').or_(v(''))
			'media_thumb':   media.get('thumbUrl').or_(v(''))
			'media_blur':    media.get('blurUrl').or_(v(''))
			'media_preview': media.get('previewUrl').or_(v(''))
			'preview':       v(preview)
		})
	}

	return files
}

fn (mut x Ganknow) warn_preview() {
	mut s := state()
	if s.warned {
		return
	}
	s.warned = true
	x.log.warning("Downloading blurred previews. Use cookies or disable 'previews' to skip unavailable media.")
}

// GanknowPost is for a single ganknow post.
struct GanknowPost {
	Ganknow
}

fn (mut x GanknowPost) items() ! {
	ganknow_items(mut x)!
}

fn (mut x GanknowPost) posts(emit Emit) ! {
	post := x.api.post(x.group(0))!
	post.set('user', post.get('authorUser').or_(new_dict()))
	emit(post)!
}

// GanknowUser is for a ganknow user's posts.
struct GanknowUser {
	Ganknow
}

fn (mut x GanknowUser) items() ! {
	ganknow_items(mut x)!
}

fn (mut x GanknowUser) posts(emit Emit) ! {
	user := x.api.user(text.unquote(x.group(0)))!
	x.kwdict.set('user', user)
	x.api.posts(user.at('id')!, x.group(1), emit)!
}

const api_root = 'https://api.ganknow.com/v1'

@[heap]
struct GankAPI {
mut:
	extractor &Extractor
	headers   map[string]string
}

fn new_api(mut x Extractor) &GankAPI {
	mut a := &GankAPI{
		extractor: x
		headers:   {
			'Accept': 'application/json, text/plain, */*'
		}
	}

	option := x.config('token')
	mut token := ''
	if option.truthy() {
		token = option.str()
	} else {
		cookies := x.cookies.all().filter(it.name == 'auth._token.local')
		if cookies.len == 0 {
			return a
		}
		token = cookies[0].value
	}

	token = text.unquote(token)
	if !token.starts_with('Bearer ') {
		token = 'Bearer ' + token
	}
	a.headers['Authorization'] = token
	return a
}

fn (mut a GankAPI) user(username string) !Value {
	endpoint := '/users/nickname/' + username
	return a.call(endpoint, notfound: 'user')!.at('data')!
}

fn (mut a GankAPI) post(post_id string) !Value {
	endpoint := '/posts/' + post_id
	return a.call(endpoint, notfound: 'post')!.at('data')!
}

fn (mut a GankAPI) posts(user_id Value, query string, emit Emit) ! {
	params := text.parse_query(query)
	params.pop('tab')
	params.set('author', user_id)
	params.setdefault('limit', 50)
	params.set('page', text.parse_int(params.get('page'), 1))

	a.pagination('/posts', params, emit)!
}

fn (mut a GankAPI) pinned_posts(user_id Value) !Value {
	endpoint := '/posts/pinned-post/${user_id}'
	return a.call(endpoint)!.at('data')!
}

fn (mut a GankAPI) call(endpoint string, args RequestArgs) !Value {
	return a.extractor.request_json(api_root + endpoint, RequestArgs{ ...args, headers: a.headers })!
}

fn (mut a GankAPI) pagination(endpoint string, params Value, emit Emit) ! {
	limit := text.parse_int(params.get('limit'), 50)

	for {
		posts := a.call(endpoint, params: params)!.at('data')!
		if !posts.truthy() {
			break
		}

		for post in posts.iter()! {
			emit(post)!
		}

		if posts.len() < limit {
			break
		}
		params.set('page', params.get('page').int() + 1)
	}
}
