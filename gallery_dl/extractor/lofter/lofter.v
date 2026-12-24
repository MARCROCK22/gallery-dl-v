// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.lofter.com/
module lofter

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category:      'lofter'
	directory_fmt: ['{category}', '{blog_name}']
	filename_fmt:  '{id}_{num}.{extension}'
	archive_fmt:   '{id}_{num}'
	root:          'https://www.lofter.com'
}

pub const classes = [
	Class{
		...site
		name:        'LofterPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?[\w-]+\.lofter\.com/post/([0-9a-f]+)_([0-9a-f]+)'
		example:     'https://BLOG.lofter.com/post/12345678_90abcdef'
		new:         fn () Site {
			return &LofterPost{}
		}
	},
	Class{
		...site
		name:        'LofterBlogPostsExtractor'
		subcategory: 'blog-posts'
		pattern:     r'(?:https?://)?(?:www\.lofter\.com/front/blog/home-page/([\w-]+)|([\w-]+)\.lofter\.com)/?(?:$|\?|#)'
		example:     'https://BLOG.lofter.com/'
		new:         fn () Site {
			return &LofterBlogPosts{}
		}
	},
]

// Lofter is the base of the lofter extractors.
struct Lofter {
	extractor.Extractor
mut:
	api &LofterAPI = unsafe { nil }
}

fn (mut x Lofter) init() ! {
	x.api = new_api(mut x.base())
}

// LofterSite is a site whose items() is post_items().
interface LofterSite {
	Site
mut:
	posts(emit Emit) !
}

// post_items is upstream's LofterExtractor.items().
fn post_items(mut s LofterSite) ! {
	mut x := s.base()
	s.posts(fn [mut x] (item Value) ! {
		if item.is_none() {
			return
		}
		post := if item.has('post') { item.get('post') } else { item }

		post.set('blog_name', post.at('blogInfo', 'blogName')!)
		post.set('date', dt.parse_ts(post.at('publishTime')!.to_f64()! / 1000))
		post_type := post.at('type')!

		mut image_urls := []string{}
		if post_type == v(1) {
			// Article
			content := post.at('content')!.str()
			for url in text.extract_iter(content, '<img src="', '"') {
				image_urls << text.unescape(url).all_before('?')
			}
		} else if post_type == v(2) {
			// Photo
			image_urls = original_urls(post.at('photoLinks')!)!
		} else if post_type == v(4) {
			// Video
			embed := util.json_loads(post.at('embed')!.to_str()!)!
			image_urls << embed.at('originUrl')!.str()
		} else if post_type == v(5) {
			// Answer
			image_urls = original_urls(post.at('images')!)!
		} else {
			x.log.warning("${post.at('id')!}: Unsupported post type '${post_type}'.")
		}

		post.set('count', image_urls.len)
		x.yield_directory(post)!
		for i, url in image_urls {
			post.set('num', i + 1)
			x.yield_url(url, text.nameext_from_url(url, post))!
		}
	})!
}

// original_urls are the URLs in the JSON list of a post's images. 'orign' is the site's spelling.
fn original_urls(images Value) ![]string {
	mut urls := []string{}
	for image in util.json_loads(images.to_str()!)!.iter()! {
		urls << image.at('orign')!.as_str('partition')!.all_before('?')
	}
	return urls
}

// LofterPost is for a lofter post
struct LofterPost {
	Lofter
}

fn (mut x LofterPost) items() ! {
	post_items(mut x)!
}

fn (mut x LofterPost) posts(emit Emit) ! {
	blog_id := parse_hex(x.group(0))!
	post_id := parse_hex(x.group(1))!
	emit(x.api.post(blog_id, post_id)!)!
}

// parse_hex is Python's int(s, 16).
fn parse_hex(s string) !Value {
	return value.parse_int(s, 16) or {
		return value.new_error('ValueError', 'invalid literal for int() with base 16: ${value.str_repr(s)}')
	}
}

// LofterBlogPosts is for a lofter blog's posts
struct LofterBlogPosts {
	Lofter
}

fn (mut x LofterBlogPosts) items() ! {
	post_items(mut x)!
}

fn (mut x LofterBlogPosts) posts(emit Emit) ! {
	blog_name := if x.group(0) != '' { x.group(0) } else { x.group(1) }
	x.api.blog_posts(blog_name, emit)!
}

@[heap]
struct LofterAPI {
mut:
	extractor &extractor.Extractor
}

fn new_api(mut x extractor.Extractor) &LofterAPI {
	return &LofterAPI{
		extractor: x
	}
}

fn (mut a LofterAPI) blog_posts(blog_name string, emit Emit) ! {
	endpoint := '/v2.0/blogHomePage.api'
	params := value.dict({
		'method':     v('getPostLists')
		'offset':     v(0)
		'limit':      v(200)
		'blogdomain': v(blog_name + '.lofter.com')
	})
	a.pagination(endpoint, params, emit)!
}

fn (mut a LofterAPI) post(blog_id Value, post_id Value) !Value {
	endpoint := '/oldapi/post/detail.api'
	params := value.dict({
		'targetblogid': blog_id
		'postid':       post_id
	})
	return a.call(endpoint, params)!.at('posts')!.idx(0)!
}

fn (mut a LofterAPI) call(endpoint string, data Value) !Value {
	url := 'https://api.lofter.com' + endpoint
	params := v({
		'product': 'lofter-android-7.9.10'
	})
	response := a.extractor.request(url, method: 'POST', params: params, data: data)!
	info := response.json()!

	status := info.at('meta', 'status')!
	if status == v(4200) {
		return exception.not_found('blog')
	}

	if status != v(200) {
		a.extractor.log.debug('Server response: ${info}')
		return exception.abort('API request failed')
	}

	return info.at('response')!
}

fn (mut a LofterAPI) pagination(endpoint string, params Value, emit Emit) ! {
	for {
		data := a.call(endpoint, params)!
		posts := data.at('posts')!

		for post in posts.iter()! {
			emit(post)!
		}

		offset := data.at('offset')!.to_int()!.int()
		if offset < 0 {
			break
		}

		if params.at('offset')!.int() + posts.len() < offset {
			break
		}
		params.set('offset', offset)
	}
}
