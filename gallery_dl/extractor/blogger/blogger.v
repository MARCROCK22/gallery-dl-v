// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Blogger blogs
module blogger

import gallery_dl.dt
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.random
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, v }

const family = extractor.new_family('blogger', [
	Instance{
		category: 'blogspot'
		pattern:  r'[\w-]+\.blogspot\.com'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:  'blogger'
	directory_fmt: ['blogger', '{blog[name]}', '{post[date]:%Y-%m-%d} {post[title]}']
	filename_fmt:  '{num:>03}.{extension}'
	archive_fmt:   '{post[id]}_{num}'
	family:        family
}

pub const classes = [
	Class{
		...site
		name:        'BloggerPostExtractor'
		subcategory: 'post'
		pattern:     r'(/\d\d\d\d/\d\d/[^/?#]+\.html)'
		example:     'https://BLOG.blogspot.com/1970/01/TITLE.html'
		new:         fn () Site {
			return &BloggerPost{}
		}
	},
	Class{
		...site
		name:        'BloggerBlogExtractor'
		subcategory: 'blog'
		pattern:     '/?\$'
		example:     'https://BLOG.blogspot.com/'
		new:         fn () Site {
			return &BloggerBlog{}
		}
	},
	Class{
		...site
		name:        'BloggerSearchExtractor'
		subcategory: 'search'
		pattern:     r'/search/?\?q=([^&#]+)'
		example:     'https://BLOG.blogspot.com/search?q=QUERY'
		new:         fn () Site {
			return &BloggerSearch{}
		}
	},
	Class{
		...site
		name:        'BloggerLabelExtractor'
		subcategory: 'label'
		pattern:     '/search/label/([^/?#]+)'
		example:     'https://BLOG.blogspot.com/search/label/LABEL'
		new:         fn () Site {
			return &BloggerLabel{}
		}
	},
]

const size_pattern = r'(/|=)(?:[sw]\d+|w\d+-h\d+)(?=/|$)'

// original is the URL of an image in its original size.
pub fn original(url string) string {
	return re.re(size_pattern).sub(r'\1s0', url).replace_once('http:', 'https:')
}

// Blogger is the base of the blogger extractors.
struct Blogger {
	extractor.Extractor
mut:
	api    &BloggerAPI = unsafe { nil }
	blog   string
	videos bool
}

// BlogSite is a site whose items() is blog_items().
interface BlogSite {
	Site
mut:
	blogger() &Blogger
	// posts emits all relevant post objects.
	posts(blog Value, emit Emit) !
	// metadata returns additional metadata, or None.
	metadata() Value
}

fn (mut x Blogger) blogger() &Blogger {
	return unsafe { &x }
}

fn (mut x Blogger) metadata() Value {
	return value.none_
}

fn (mut x Blogger) init() ! {
	x.api = new_api(mut x)
	x.blog = x.root.all_after_last('/')
	x.videos = x.config('videos', v(true)).truthy()
}

const video_pattern = r"src=[" + '"' + r"']https?://www\.blogger\.com/video\.g\?token=([^" + '"' + r"']+)"
const image_pattern = r'src="(https?://(?:blogger\.googleusercontent\.com/img|lh\d+(?:-\w+)?\.googleusercontent\.com|\d+\.bp\.blogspot\.com)/[^"]+)'

// blog_items is BloggerExtractor.items().
fn blog_items(mut s BlogSite) ! {
	mut x := s.blogger()
	blog := x.api.blog_by_url('http://' + x.blog)!
	blog.set('pages', blog.at('pages', 'totalItems')!)
	blog.set('posts', blog.at('posts', 'totalItems')!)
	blog.set('date', dt.parse_iso(blog.at('published')!))
	remove(blog, 'selfLink')!

	metadata := s.metadata()

	s.posts(blog, fn [mut x, blog, metadata] (post Value) ! {
		content := post.at('content')!.str()

		mut files := re.re(image_pattern).findall(content).map(original(it))

		if x.videos && (content.contains('id="BLOG_video-')
			|| content.contains('class="BLOG_video_')) {
			x.extract_videos(mut files, post)!
		}

		post.set('author', post.at('author', 'displayName')!)
		post.set('replies', post.at('replies', 'totalItems')!)
		post.set('content', text.remove_html(content))
		post.set('date', dt.parse_iso(post.at('published')!))
		remove(post, 'selfLink')!
		remove(post, 'blog')!

		data := dict({
			'blog': blog
			'post': post
		})
		data.update(metadata)
		x.yield_directory(data)!

		for i, url in files {
			data.set('num', i + 1)
			data.set('url', url)
			x.yield_url(url, text.nameext_from_url(url, data))!
		}
	})!
}

// remove is `del data[key]`.
fn remove(data Value, key string) ! {
	data.at(key)!
	data.delete(key)
}

fn (mut x Blogger) extract_videos(mut files []string, post Value) ! {
	url := 'https://${x.blog}/feeds/posts/default/${post.at('id')!}'
	params := {
		'alt':           'json'
		'v':             '2'
		'dynamicviews':  '1'
		'rewriteforssl': 'true'
	}

	data := x.request_json(url, params: v(params))!
	html := data.at('entry', 'content', r'$t')!.str()

	video_params := {
		'rpcids':      'WcwnYd'
		'source-path': '/video.g'
		// randint(1_000_000_000_000_000_000, 9_999_999_999_999_999_999)
		'f.sid':       (u64(1_000_000_000_000_000_000) +
			u64(random.randint(0, 8_999_999_999_999_999_999))).str()
		'bl':          'boq_bloggeruiserver_20260428.03_p0'
		'hl':          'en-US'
		'rt':          'c'
	}

	for token in re.re(video_pattern).findall(html) {
		files << x.extract_video(token, v(video_params)) or {
			x.log.traceback(err)
			x.log.warning("${post.at('id')!}: Failed to extract video '${token}'")
			continue
		}
	}
}

fn (mut x Blogger) extract_video(token string, params Value) !string {
	url := 'https://www.blogger.com/_/BloggerVideoPlayerUi/data/batchexecute'
	page := x.request(url,
		method: 'POST'
		params: params
		data:   v({
			'f.req': '[[["WcwnYd","[\\"${token}\\",\\"\\",0]",null,"generic"]]]'
		})
	)!.text()
	data := util.json_loads('[[' + text.extr(page, '\n[[', ']]\n') + ']]')!
	info := data.idx(0)!.idx(2)!
	if !info.is_str() {
		return value.new_error('TypeError',
			'the JSON object must be str, bytes or bytearray, not ${info.type_name()}')
	}
	return best_format(util.json_loads(info.s)!.idx(2)!)!.idx(0)!.str()
}

fn best_format(formats Value) !Value {
	mut best := formats.idx(0) or {
		return value.new_error('ValueError', 'max() arg is an empty sequence')
	}
	for format in formats.iter()! {
		if format.idx(1)!.compare(best.idx(1)!)! > 0 {
			best = format
		}
	}
	return best
}

// BloggerPost is for a single blog post.
struct BloggerPost {
	Blogger
}

fn (mut x BloggerPost) items() ! {
	blog_items(mut x)!
}

fn (mut x BloggerPost) posts(blog Value, emit Emit) ! {
	emit(x.api.post_by_path(blog.at('id')!, x.group(-1))!)!
}

// BloggerBlog is for an entire Blogger blog.
struct BloggerBlog {
	Blogger
}

fn (mut x BloggerBlog) items() ! {
	blog_items(mut x)!
}

fn (mut x BloggerBlog) posts(blog Value, emit Emit) ! {
	x.api.blog_posts(blog.at('id')!, value.none_, emit)!
}

// BloggerSearch is for Blogger search results.
struct BloggerSearch {
	Blogger
mut:
	query string
}

fn (mut x BloggerSearch) items() ! {
	blog_items(mut x)!
}

fn (mut x BloggerSearch) metadata() Value {
	x.query = text.unquote(x.group(-1))
	return dict({
		'query': v(x.query)
	})
}

fn (mut x BloggerSearch) posts(blog Value, emit Emit) ! {
	x.api.blog_search(blog.at('id')!, x.query, emit)!
}

// BloggerLabel is for Blogger posts by label.
struct BloggerLabel {
	Blogger
mut:
	label string
}

fn (mut x BloggerLabel) items() ! {
	blog_items(mut x)!
}

fn (mut x BloggerLabel) metadata() Value {
	x.label = text.unquote(x.group(-1))
	return dict({
		'label': v(x.label)
	})
}

fn (mut x BloggerLabel) posts(blog Value, emit Emit) ! {
	x.api.blog_posts(blog.at('id')!, v(x.label), emit)!
}

const api_key = 'AIzaSyCN9ax34oMMyM07g_M-5pjeDp_312eITK8'

// BloggerAPI is a minimal interface for the Blogger API v3.
//
// https://developers.google.com/blogger
@[heap]
struct BloggerAPI {
	api_key Value
mut:
	extractor &Blogger
}

fn new_api(mut x Blogger) &BloggerAPI {
	return &BloggerAPI{
		extractor: x.blogger()
		api_key:   x.config('api-key').or_(v(api_key))
	}
}

fn (mut a BloggerAPI) blog_by_url(url string) !Value {
	return a.call('/blogs/byurl', dict({
		'url': v(url)
	}), 'blog')!
}

fn (mut a BloggerAPI) blog_posts(blog_id Value, label Value, emit Emit) ! {
	a.pagination('/blogs/${blog_id}/posts', dict({
		'labels': label
	}), emit)!
}

fn (mut a BloggerAPI) blog_search(blog_id Value, query string, emit Emit) ! {
	a.pagination('/blogs/${blog_id}/posts/search', dict({
		'q': v(query)
	}), emit)!
}

fn (mut a BloggerAPI) post_by_path(blog_id Value, path string) !Value {
	return a.call('/blogs/${blog_id}/posts/bypath', dict({
		'path': v(path)
	}), 'post')!
}

fn (mut a BloggerAPI) call(endpoint string, params Value, notfound string) !Value {
	url := 'https://www.googleapis.com/blogger/v3' + endpoint
	params.set('key', a.api_key)
	return a.extractor.request_json(url, params: params, notfound: notfound)!
}

fn (mut a BloggerAPI) pagination(endpoint string, params Value, emit Emit) ! {
	for {
		data := a.call(endpoint, params, '')!
		if data.has('items') {
			for post in data.at('items')!.arr() {
				emit(post)!
			}
		}
		if !data.has('nextPageToken') {
			return
		}
		params.set('pageToken', data.at('nextPageToken')!)
	}
}
