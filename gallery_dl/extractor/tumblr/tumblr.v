// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.tumblr.com/
module tumblr

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.oauth
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { DateTime, Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:tumblr:(?:https?://)?([^/]+)|(?:https?://)?(?:(?:www\.)?tumblr\.com/(?:blog/(?:view/)?)?([\w:-]+)|([\w-]+\.tumblr\.com)))'

// site is what the classes have in common.
const site = Class{
	category:      'tumblr'
	directory_fmt: ['{category}', '{blog_name}']
	filename_fmt:  '{category}_{blog_name}_{id}_{num:>02}.{extension}'
	archive_fmt:   '{id}_{num}'
}

pub const classes = [
	Class{
		...site
		name:        'TumblrUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'(?:/page/\d+|/archive)?/?$'
		example:     'https://www.tumblr.com/BLOG'
		new:         fn () Site {
			return &TumblrUser{}
		}
	},
	Class{
		...site
		name:        'TumblrPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(?:post/|image/)?(\d+)'
		example:     'https://www.tumblr.com/BLOG/12345'
		new:         fn () Site {
			return &TumblrPost{}
		}
	},
	Class{
		...site
		name:        'TumblrTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '(?:/archive)?/tagged/([^/?#]+)'
		example:     'https://www.tumblr.com/BLOG/tagged/TAG'
		new:         fn () Site {
			return &TumblrTag{}
		}
	},
	Class{
		...site
		name:        'TumblrDayExtractor'
		subcategory: 'day'
		pattern:     base_pattern + r'/day/(\d\d\d\d/\d\d/\d\d)'
		example:     'https://www.tumblr.com/BLOG/day/1970/01/01'
		new:         fn () Site {
			return &TumblrDay{}
		}
	},
	Class{
		...site
		name:          'TumblrLikesExtractor'
		subcategory:   'likes'
		directory_fmt: ['{category}', '{blog_name}', 'likes']
		archive_fmt:   'f_{blog[name]}_{id}_{num}'
		pattern:       base_pattern + '/likes'
		example:       'https://www.tumblr.com/BLOG/likes'
		new:           fn () Site {
			return &TumblrLikes{}
		}
	},
	Class{
		...site
		name:        'TumblrFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/following'
		example:     'https://www.tumblr.com/BLOG/following'
		new:         fn () Site {
			return &TumblrFollowing{}
		}
	},
	Class{
		...site
		name:        'TumblrFollowersExtractor'
		subcategory: 'followers'
		pattern:     base_pattern + '/followers'
		example:     'https://www.tumblr.com/BLOG/followers'
		new:         fn () Site {
			return &TumblrFollowers{}
		}
	},
	Class{
		...site
		name:        'TumblrSearchExtractor'
		subcategory: 'search'
		pattern:     r'(?:https?://)?(?:www\.)?tumblr\.com/search/([^/?#]+)(?:/([^/?#]+)(?:/([^/?#]+))?)?(?:/?\?([^#]+))?'
		example:     'https://www.tumblr.com/search/QUERY'
		new:         fn () Site {
			return &TumblrSearch{}
		}
	},
]

const post_types = ['text', 'quote', 'link', 'answer', 'video', 'audio', 'photo', 'chat', 'search']

// File is a message for a file or an external link: a tuple of upstream's `files`.
struct File {
	queue bool // Message.Queue
	url   string
	data  Value
}

// Tumblr is the base of the tumblr extractors.
struct Tumblr {
	extractor.Extractor
mut:
	api              &TumblrAPI = unsafe { nil }
	blog             string
	types            []string
	avatar           bool
	inline           bool
	inline_body      Value // the 'inline' option: whose text to look at
	reblogs          Value
	external         bool
	original         bool
	fallback_delay   Value
	fallback_retries Value
	date_min         Value
	last_blog        Value // of the posts so far: `blog` of upstream's items()
}

// TumblrSite is a site whose items() is tumblr_items().
interface TumblrSite {
	Site
mut:
	tumblr() &Tumblr
	// posts emits all relevant posts.
	posts(emit Emit) !
}

fn (mut x Tumblr) tumblr() &Tumblr {
	return unsafe { &x }
}

fn (mut x Tumblr) init() ! {
	x.init_types(x.setup_posttypes()!)!
}

// init_types is _init() with the result of _setup_posttypes().
fn (mut x Tumblr) init_types(types []string) ! {
	name := x.group(1)
	x.blog = if name.starts_with('t:') {
		name
	} else if name != '' {
		name + '.tumblr.com'
	} else if x.group(0) != '' {
		x.group(0)
	} else {
		x.group(2)
	}

	x.api = new_api(mut x)!
	x.types = types
	x.avatar = x.config('avatar', v(false)).truthy()
	x.inline_body = x.config('inline', v(true))
	x.inline = x.inline_body.truthy()
	x.reblogs = x.config('reblogs', v(true))
	x.external = x.config('external', v(false)).truthy()
	x.original = x.config('original', v(true)).truthy()
	x.fallback_delay = x.config('fallback-delay', v(120.0))
	x.fallback_retries = x.config('fallback-retries', v(2))

	if x.types.len == 1 {
		x.api.posts_type = v(x.types[0])
	} else if x.types.len == 0 {
		x.log.warning('no valid post types selected')
	}

	x.date_min, x.api.before = x.get_date_min_max(v(0), value.none_)
}

fn (mut x Tumblr) skip_date(date DateTime) !bool {
	x.api.before = v(i64(dt.to_ts(date)))
	return true
}

// tumblr_items is TumblrExtractor.items().
fn tumblr_items(mut s TumblrSite) ! {
	mut x := s.tumblr()
	s.posts(fn [mut x] (post Value) ! {
		if x.date_min.compare(post.at('timestamp')!)! > 0 {
			return value.stop_iteration()
		}
		if post.at('type')!.str() !in x.types {
			return
		}
		x.post_items(post)!
	}) or { value.stopped(err)! }
}

// post_items is the part of items() for one post.
fn (mut x Tumblr) post_items(post Value) ! {
	if post.has('blog') {
		x.last_blog = post.at('blog')!
		x.blog = x.last_blog.at('name')!.to_str()! + '.tumblr.com'
	} else {
		if !x.last_blog.truthy() {
			x.last_blog = x.api.info(x.blog)!
			x.last_blog.set('uuid', x.blog)

			if x.avatar {
				url := x.api.avatar(x.blog)!
				x.yield_directory(dict({
					'blog': x.last_blog
				}))!
				x.yield_file(prepare_avatar(url, post.copy(), x.last_blog))!
			}
		}

		post.set('blog', x.last_blog)
	}

	reblog := post.has('reblogged_from_id')
	if reblog && x.skip_reblog(post) {
		x.log.debug('${post.get('id')}: Skipping reblogged post from ${post.get('reblogged_from_name')}')
		return
	}
	post.set('reblogged', reblog)

	files := x.extract_files(post)!
	post.set('date', dt.parse_ts(post.at('timestamp')!))
	post.set('count', files.len)
	post.delete('trail')
	if post.has('source') {
		post.set('Source', post.pop('source'))
	}

	x.yield_directory(post)!
	for i, file in files {
		post.set('num', i + 1)
		file.data.update(post)
		x.yield_file(file)!
	}
}

fn (mut x Tumblr) extract_files(post Value) ![]File {
	mut files := []File{}

	if post.has('photos') { // type "photo" or "link"
		for photo in post.pop('photos').iter()! {
			file := dict({
				'source': v('photo')
				'photo':  photo
			})

			mut best_photo := photo.at('original_size')!
			for alt_photo in photo.at('alt_sizes')!.iter()! {
				if alt_photo.at('height')!.compare(best_photo.at('height')!)! > 0
					|| alt_photo.at('width')!.compare(best_photo.at('width')!)! > 0 {
					best_photo = alt_photo
				}
			}
			photo.update(best_photo)
			photo.delete('original_size')
			photo.delete('alt_sizes')

			mut url := photo.at('url')!.str()
			if x.original && url.contains('/s2048x3072/')
				&& (photo.at('width')! == v(2048) || photo.at('height')! == v(3072)) {
				updated, fb := x.original_photo(url)
				url = updated
				photo.set('url', url)
				if fb {
					file.set('_fallback', x.original_image_fallback(url, post.at('id')!))
				}
			}
			files << prepare_image(url, file)
		}
	}

	audio_url := post.get('audio_url') // type "audio"
	if audio_url.is_str() && audio_url.s.starts_with('https://a.tumblr.com/') {
		files << prepare(audio_url.s, v({
			'source': 'audio'
		}))
	}

	video_url := post.get('video_url') // type "video"
	if video_url.truthy() {
		files << prepare(original_video(video_url.str()), v({
			'source': 'video'
		}))
	}

	if x.inline && post.has('reblog') { // inline media
		// only "chat" posts are missing a "reblog" key in their
		// API response, but they can't contain images/videos anyway
		mut seen := map[string]bool{}
		for source in ['answer', 'question'] {
			txt := post.get(source)
			if txt.truthy() {
				files << x.extract_inline(post, source, mut seen, txt.to_str()!)!
			}
		}
		txt := x.extract_body(post)!
		if txt != '' {
			files << x.extract_inline(post, 'inline', mut seen, txt)!
		}
	}

	if x.external { // external links
		url := post.get('permalink_url').or_(post.get('url'))
		if url.truthy() {
			files << File{
				queue: true
				url:   url.str()
				data:  dict({
					'source':    v('external')
					'extension': value.none_
				})
			}
		}
	}

	return files
}

fn (mut x Tumblr) yield_file(file File) ! {
	if file.queue {
		x.yield_queue(file.url, file.data)!
	} else {
		x.yield_url(file.url, file.data)!
	}
}

// yield_blog is TumblrExtractor.items_blogs() for one of the blogs.
fn (mut x Tumblr) yield_blog(blog Value) ! {
	blog.set('_extractor', 'TumblrUserExtractor')
	x.yield_queue(blog.at('url')!.str(), blog)!
}

fn (mut x Tumblr) setup_posttypes() ![]string {
	option := x.config('posts', v('all'))

	if option == v('all') {
		return post_types
	}
	if !option.truthy() {
		return []
	}

	names := if option.is_str() { option.s.split(',') } else { option.iter()!.map(it.str()) }
	mut types := []string{}
	mut invalid := []string{}
	for name in names {
		if name in post_types {
			if name !in types {
				types << name
			}
		} else if name !in invalid {
			invalid << name
		}
	}
	if invalid.len > 0 {
		invalid.sort()
		x.log.warning("Invalid post types: '${invalid.join("', '")}'")
	}
	return types
}

fn prepare(url string, file Value) File {
	text.nameext_from_url(url, file)
	_, _, hash := text.partition(file.get('filename').str(), '_')
	file.set('hash', hash)
	return File{
		url:  url
		data: file
	}
}

fn prepare_image(url string, file Value) File {
	text.nameext_from_url(url, file)

	// try ".gifv" (#3095)
	// it's unknown whether all gifs in this case are actually webps
	// incorrect extensions will be corrected by 'adjust-extensions'
	if file.get('extension') == v('gif') {
		file.set('_fallback', [url + 'v'])
		file.set('_http_headers', dict({
			// copied from chrome 106
			'Accept': v('image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8')
		}))
	}

	filename := file.get('filename').str()
	parts := filename.split('_')
	mut hash := parts[1] or { filename }
	if hash == 'inline' && parts.len > 1 {
		hash = parts[2] or { filename }
	}
	// if the filename doesn't follow the usual pattern, it is the hash (#129)
	file.set('hash', hash)

	return File{
		url:  url
		data: file
	}
}

fn prepare_avatar(url string, file Value, blog Value) File {
	text.nameext_from_url(url, file)
	file.set('num', 1)
	file.set('count', 1)
	file.set('blog', blog)
	file.set('reblogged', false)
	file.set('type', 'avatar')
	file.set('id', 'avatar')
	file.set('hash', 'avatar')
	return File{
		url:  url
		data: file
	}
}

fn (x &Tumblr) skip_reblog(post Value) bool {
	if x.reblogs == v('same-blog') {
		return x.skip_reblog_same_blog(post)
	}
	return !x.reblogs.truthy()
}

fn (x &Tumblr) skip_reblog_same_blog(post Value) bool {
	uuid := post.at('blog', 'uuid') or { v(x.blog) }
	return uuid != post.get('reblogged_root_uuid')
}

fn (x &Tumblr) extract_body(post Value) !string {
	reblog := post.at('reblog')!
	if x.inline_body == v('reblog') {
		return reblog.at('comment')!.or_(v('')).to_str()!
	}
	if x.inline_body == v('original') {
		tree := reblog.at('tree_html')!
		return if tree.truthy() {
			tree.to_str()!
		} else {
			reblog.at('comment')!.or_(v('')).to_str()!
		}
	}
	return reblog.at('comment')!.to_str()! + reblog.at('tree_html')!.to_str()!
}

fn (mut x Tumblr) extract_inline(post Value, source string, mut seen map[string]bool, txt string) ![]File {
	mut files := []File{}
	more := (txt.index('>[[MORE]]<') or { -1 }) + 1
	for m in re.re(r'<(?:img|source()) [^>]*src="([^"]+)"').finditer(txt) {
		file := dict({
			'source':      v(source)
			'keepreading': v(more > 0 && m.end() > more)
		})

		mut url := m.group(2)
		if !m.has(1) {
			if url !in seen {
				seen[url] = true
				updated, fb := x.original_inline_image(url)
				if fb {
					file.set('_fallback', x.original_image_fallback(updated, post.at('id')!))
				}
				files << prepare_image(updated, file)
			}
		} else {
			url = original_video(url)
			if url !in seen {
				seen[url] = true
				files << prepare(url, file)
			}
		}
	}
	return files
}

fn (mut x Tumblr) original_photo(url string) (string, bool) {
	resized := url.replace_once('/s2048x3072/', '/s99999x99999/')
	return x.update_image_token(resized)
}

fn (mut x Tumblr) original_inline_image(url string) (string, bool) {
	if x.original {
		resized, n := re.re(r'/s\d+x\d+/').subn('/s99999x99999/', url, 1)
		if n > 0 {
			return x.update_image_token(resized)
		}
	}
	return re.re(r'https?://(\d+\.media\.tumblr\.com(?:/[0-9a-f]+)?/tumblr(?:_inline)?_[^_]+)_\d+\.([0-9a-z]+)').sub(r'https://\1_1280.\2',
		url), false
}

fn original_video(url string) string {
	return re.re(r'https?://((?:vt|vtt|ve)(?:\.media)?\.tumblr\.com/tumblr_[^_]+)_\d+\.([0-9a-z]+)').sub(r'https://\1.\2',
		url)
}

fn (mut x Tumblr) update_image_token(resized string) (string, bool) {
	response := x.request(resized,
		headers: {
			'Accept': 'text/html,*/*;q=0.8'
		}
	) or { return resized, true }
	updated := text.extr(response.text(), '" src="', '"')
	return updated, resized == updated
}

// original_image_fallback is a generator: it waits and makes a request for each of its URLs.
fn (mut x Tumblr) original_image_fallback(url string, post_id Value) Value {
	mut num := i64(0)
	mut done := false
	return value.iterator('generator', fn [mut x, url, post_id, mut num, mut done] () !Value {
		retries := x.fallback_retries.to_int()!.int()
		if !done && (retries < 0 || num < retries) {
			num++
			x.sleep(x.fallback_delay.to_f64()!, 'image token')
			updated, _ := x.update_image_token(url)
			return v(updated)
		}
		if !done {
			done = true
			x.log.warning('Unable to fetch higher-resolution version of ${url} (${post_id})')
		}
		return value.stop_iteration()
	})
}

struct TumblrUser {
	Tumblr
}

fn (mut x TumblrUser) items() ! {
	tumblr_items(mut x)!
}

fn (mut x TumblrUser) posts(emit Emit) ! {
	x.api.posts(x.blog, new_dict(), emit)!
}

struct TumblrPost {
	Tumblr
}

fn (mut x TumblrPost) init() ! {
	x.init_types(post_types)!
}

fn (mut x TumblrPost) items() ! {
	tumblr_items(mut x)!
}

fn (mut x TumblrPost) posts(emit Emit) ! {
	x.date_min = v(0)
	x.api.posts(x.blog, dict({
		'id': v(x.group(3))
	}), emit)!
}

struct TumblrTag {
	Tumblr
}

fn (mut x TumblrTag) items() ! {
	tumblr_items(mut x)!
}

fn (mut x TumblrTag) posts(emit Emit) ! {
	tag := text.unquote(x.group(3).replace('-', ' '))
	x.kwdict.set('search_tags', tag)
	x.api.posts(x.blog, dict({
		'tag': v(tag)
	}), emit)!
}

struct TumblrDay {
	Tumblr
}

fn (mut x TumblrDay) items() ! {
	tumblr_items(mut x)!
}

fn (mut x TumblrDay) posts(emit Emit) ! {
	parts := x.group(3).split('/')
	ordinal := dt.datetime(parts[0].int(), parts[1].int(), parts[2].int())!.ordinal()

	// 719163 == date(1970, 1, 1).toordinal()
	date_min := (ordinal - 719163) * 86400
	x.date_min = v(date_min)
	x.api.before = v(date_min + 86400)
	x.api.posts(x.blog, new_dict(), emit)!
}

struct TumblrLikes {
	Tumblr
}

fn (mut x TumblrLikes) items() ! {
	tumblr_items(mut x)!
}

fn (mut x TumblrLikes) posts(emit Emit) ! {
	x.api.likes(x.blog, emit)!
}

struct TumblrFollowing {
	Tumblr
}

fn (mut x TumblrFollowing) items() ! {
	x.api.following(x.blog, fn [mut x] (blog Value) ! {
		x.yield_blog(blog)!
	})!
}

struct TumblrFollowers {
	Tumblr
}

fn (mut x TumblrFollowers) items() ! {
	x.api.followers(x.blog, fn [mut x] (blog Value) ! {
		x.yield_blog(blog)!
	})!
}

struct TumblrSearch {
	Tumblr
}

fn (mut x TumblrSearch) items() ! {
	tumblr_items(mut x)!
}

fn (mut x TumblrSearch) posts(emit Emit) ! {
	params := text.parse_query(x.group(3))
	mode := if x.has_group(1) { v(x.group(1)) } else { value.none_ }
	x.api.search(text.unquote(x.group(0)), params, mode, x.group(2), emit)!
}

const api_root = 'https://api.tumblr.com'
const default_api_key = 'O3hU2tMi5e4Qs5t3vezEi6L0qRORJ5y9oUpSGsrWu8iA3UCc3B'
const default_api_secret = 'sFdsK3PDdP2QpYMRAoq0oDnw0sFS24XigXmdfnaeNZpJpqAn03'

// blog_cache has the information about blogs of all extractors.
const blog_cache = new_dict()

// TumblrAPI is an interface for the Tumblr API v2.
//
// https://github.com/tumblr/docs/blob/master/api.md
@[heap]
struct TumblrAPI {
	oauth.OAuth1API
mut:
	extractor  &Tumblr
	posts_type Value
	before     Value
}

fn new_api(mut x Tumblr) !&TumblrAPI {
	mut base := x.base()
	return &TumblrAPI{
		OAuth1API: oauth.new_api(mut base, v(default_api_key), v(default_api_secret))!
		extractor: x.tumblr()
	}
}

// info returns general information about a blog.
fn (mut a TumblrAPI) info(blog string) !Value {
	if blog_cache.has(blog) {
		return blog_cache.at(blog)!
	}
	params := if a.api_key.truthy() {
		dict({
			'api_key': a.api_key
		})
	} else {
		value.none_
	}
	info := a.call('/v2/blog/${blog}/info', params)!.at('blog')!
	blog_cache.set(blog, info)
	return info
}

// avatar retrieves a blog avatar.
fn (mut a TumblrAPI) avatar(blog string) !string {
	size := '512'
	if a.api_key.truthy() {
		return '${api_root}/v2/blog/${blog}/avatar/${size}?api_key=${a.api_key}'
	}
	params := dict({
		'size': v(size)
	})
	return a.call('/v2/blog/${blog}/avatar', params, allow_redirects: false)!.at('avatar_url')!.str()
}

// posts retrieves published posts.
fn (mut a TumblrAPI) posts(blog string, params Value, emit Emit) ! {
	params.set('offset', a.extractor.config('offset'))
	params.set('reblog_info', 'true')
	params.set('type', a.posts_type)
	params.set('before', a.before)

	if a.before.truthy() && params.get('offset').truthy() {
		a.log.warning("'offset' and 'date-max' cannot be used together")
	}

	a.pagination('/v2/blog/${blog}/posts', params, blog, emit)!
}

// likes retrieves liked posts.
fn (mut a TumblrAPI) likes(blog string, emit Emit) ! {
	endpoint := '/v2/blog/${blog}/likes'
	params := dict({
		'before': a.before
	})
	if a.api_key.truthy() {
		params.set('api_key', a.api_key)
	}

	for {
		posts := a.call(endpoint, params)!.at('liked_posts')!
		if !posts.truthy() {
			return
		}
		for post in posts.iter()! {
			emit(post)!
		}
		params.set('before', posts.idx(-1)!.at('liked_timestamp')!)
	}
}

fn (mut a TumblrAPI) following(blog string, emit Emit) ! {
	a.pagination_blogs('/v2/blog/${blog}/following', emit)!
}

fn (mut a TumblrAPI) followers(blog string, emit Emit) ! {
	a.pagination_blogs('/v2/blog/${blog}/followers', emit)!
}

// search retrieves search results.
fn (mut a TumblrAPI) search(query string, params Value, mode Value, post_type string, emit Emit) ! {
	params.set('days', params.pop('t'))
	params.set('query', query)
	params.set('mode', mode)
	params.set('reblog_info', if a.extractor.reblogs.truthy() { 'true' } else { 'false' })
	if post_type != '' {
		params.set('post_type_filter', post_type)
	}

	a.pagination('/v2/timeline/search', params, '', emit)!
}

// consumer_key is self.session.auth.consumer_key: only a session that signs its requests has one.
fn (a &TumblrAPI) consumer_key() !Value {
	if voidptr(a.session) == voidptr(a.extractor.session) {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'consumer_key'")
	}
	return a.extractor.config('api-key', v(default_api_key))
}

fn (mut a TumblrAPI) call(endpoint string, params Value, args RequestArgs) !Value {
	url := api_root + endpoint

	for {
		response := a.request(url, RequestArgs{
			...args
			params: params
		})!

		mut status := response.status
		mut data := v(response.text())
		if parsed := response.json() {
			data = parsed
			status = int(data.at('meta', 'status')!.to_int()!.int())
			if 200 <= status && status < 400 {
				return data.at('response')!
			}
		}

		a.log.debug(data.str())

		if status == 403 {
			if data.is_str() {
				return value.new_error('AttributeError', "'str' object has no attribute 'get'")
			}
			msg := data.get('response')
			if msg == v('You do not have permission to view this blog') && a.api_key.is_none() {
				a.log.debug("Retrying with 'api_key' authentication")
				a.api_key = a.consumer_key()!
				if params.is_none() {
					return value.new_error('TypeError', "'NoneType' object does not support item assignment")
				}
				params.set('api_key', a.api_key)
				a.session = a.extractor.session
				continue
			}
			return exception.authorization(if msg.is_str() { "'${msg}'" } else { '' })
		} else if status == 404 {
			detail := not_found_detail(data) or { value.none_ }

			if detail.is_str() && detail.s.contains('only viewable within the Tumblr dashboard') {
				if a.api_key.is_none() {
					a.log.info("Ensure your 'access-token' and 'access-token-secret' belong to the same application as 'api-key' and 'api-secret'")
				} else {
					a.log.info("Run 'gallery-dl oauth:tumblr' to access dashboard-only blogs")
				}
				return exception.authorization(detail.s)
			}
			return exception.not_found('user or post')
		} else if status == 429 {
			// daily rate limit
			if response.headers.get_or('x-ratelimit-perday-remaining', '') == '0' {
				a.log.info('Daily API rate limit exceeded')
				reset := if val := response.headers.get('x-ratelimit-perday-reset') {
					v(val)
				} else {
					value.none_
				}

				api_key := if a.api_key.truthy() { a.api_key } else { a.consumer_key()! }
				if api_key == v(default_api_key) {
					a.log.info('Register your own OAuth application and use its credentials to prevent this error: https://gdl-org.github.io/docs/configuration.html#extractor-tumblr-api-key-api-secret')
				}

				if a.extractor.config('ratelimit') == v('wait') {
					a.wait(reset)!
					continue
				}

				t := dt.now().add(dt.timedelta(seconds: reset.to_f64()!))!
				return exception.abort('Aborting - Rate limit will reset at ${t.hour:02}:${t.minute:02}:${t.second:02}')
			}

			// hourly rate limit
			reset := response.headers.get_or('x-ratelimit-perhour-reset', '')
			if reset != '' {
				a.log.info('Hourly API rate limit exceeded')
				a.wait(v(reset))!
				continue
			}
		}

		return exception.abort(if data.truthy() { data.str() } else { '' })
	}
	return value.none_
}

fn not_found_detail(data Value) !Value {
	return data.at('errors')!.idx(0)!.at('detail')!
}

// wait waits for the seconds of a header. None is a ValueError, but '0' is not.
fn (mut a TumblrAPI) wait(seconds Value) ! {
	if !seconds.truthy() {
		a.extractor.wait()!
		return
	}
	a.extractor.wait(seconds: seconds.to_f64()!, until: v(dt.time()))!
}

// pagination emits the posts of all pages. Those of a blog put its information into the cache.
fn (mut a TumblrAPI) pagination(first string, first_params Value, blog string, emit Emit) ! {
	mut endpoint := first
	mut params := first_params
	mut cache := blog != ''
	if a.api_key.truthy() {
		params.set('api_key', a.api_key)
	}

	mut strategy := a.extractor.config('pagination').str()
	if a.extractor.config('pagination').truthy() {
		if strategy !in ['api', 'before'] && !params.has('offset') {
			a.log.warning('Unable to use "pagination": "${strategy}". Falling back to "api".')
			strategy = 'api'
		}
	} else if params.get('before').truthy() {
		strategy = 'before'
	} else if !params.has('offset') {
		strategy = 'api'
	} else {
		strategy = 'offset'
	}
	a.log.debug("Pagination strategy '${strategy}'")

	for {
		mut data := a.call(endpoint, params)!

		mut posts := value.none_
		if data.has('timeline') {
			data = data.at('timeline')!
			posts = data.at('elements')!
		} else {
			if cache {
				blog_cache.set(blog, data.at('blog')!)
				cache = false
			}
			posts = data.at('posts')!
		}

		for post in posts.iter()! {
			emit(post)!
		}

		if strategy == 'api' {
			endpoint = data.at('_links', 'next', 'href') or {
				if value.error_name(err) == 'KeyError' {
					return
				}
				return err
			}.str()
			if !params.is_none() && a.api_key.truthy() {
				endpoint = '${endpoint}&api_key=${a.api_key}'
				params = value.none_
			}
		} else if strategy == 'before' {
			if !posts.truthy() {
				return
			}
			timestamp := v(add(posts.idx(-1)!.at('timestamp')!, v(1))!)
			before := params.at('before')!
			if before.truthy() && timestamp.compare(before)! >= 0 {
				return
			}
			params.set('before', timestamp)
			params.set('offset', value.none_)
		} else { // offset
			offset := text.parse_int(params.at('offset')!) + posts.len()
			params.set('offset', offset)
			params.set('before', value.none_)
			if v(offset).compare(data.at('total_posts')!)! >= 0 {
				return
			}
		}
	}
}

// add adds two integers, but no strings.
fn add(a Value, b Value) !i64 {
	if !a.is_int() || !b.is_int() {
		return value.new_error('TypeError',
			"unsupported operand type(s) for +: '${a.type_name()}' and '${b.type_name()}'")
	}
	return a.int() + b.int()
}

fn (mut a TumblrAPI) pagination_blogs(endpoint string, emit Emit) ! {
	params := new_dict()
	if a.api_key.truthy() {
		params.set('api_key', a.api_key)
	}
	mut offset := 0
	params.set('offset', offset)

	for {
		data := a.call(endpoint, params)!

		blogs := data.at('blogs')!.iter()!
		for blog in blogs {
			emit(blog)!
		}

		offset += blogs.len
		params.set('offset', offset)
		if v(offset).compare(data.at('total_blogs')!)! >= 0 {
			return
		}
	}
}
