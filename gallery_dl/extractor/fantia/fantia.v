// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fantia.jp/
module fantia

import gallery_dl.dt
import gallery_dl.extractor { Class, Extractor, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, new_list, v }

// site is what the classes have in common.
const site = Class{
	category:      'fantia'
	directory_fmt: ['{category}', '{fanclub_id}']
	filename_fmt:  '{post_id}_{file_id}.{extension}'
	archive_fmt:   '{post_id}_{file_id}'
	root:          'https://fantia.jp'
}

pub const classes = [
	Class{
		...site
		name:        'FantiaCreatorExtractor'
		subcategory: 'creator'
		pattern:     r'(?:https?://)?(?:www\.)?fantia\.jp/fanclubs/(\d+)'
		example:     'https://fantia.jp/fanclubs/12345'
		new:         fn () Site {
			return &FantiaCreator{}
		}
	},
	Class{
		...site
		name:        'FantiaPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?(?:www\.)?fantia\.jp/posts/(\d+)'
		example:     'https://fantia.jp/posts/12345'
		new:         fn () Site {
			return &FantiaPost{}
		}
	},
	Class{
		...site
		name:        'FantiaSupportingExtractor'
		subcategory: 'supporting'
		pattern:     r'(?:https?://)?(?:www\.)?fantia\.jp/mypage/users/plans(?:\?type=((?:not_)?free))?'
		example:     'https://fantia.jp/mypage/users/plans'
		new:         fn () Site {
			return &FantiaSupporting{}
		}
	},
]

// State is what upstream keeps in the class FantiaExtractor itself.
@[heap]
struct State {
mut:
	warning bool = true
}

const state_ = &State{}

fn state() &State {
	return unsafe { state_ }
}

struct Fantia {
	Extractor
mut:
	blog_text  bool
	headers    http.Headers
	empty_plan Value
}

fn (mut x Fantia) init() ! {
	x.blog_text = x.config('text', v(true)).truthy()
	x.headers = http.new_headers({
		'Accept':           'application/json, text/plain, */*'
		'X-Requested-With': 'XMLHttpRequest'
	})
	x.empty_plan = value.dict({
		'id':          v(0)
		'price':       v(0)
		'limit':       v(0)
		'name':        v('')
		'description': v('')
		'thumb':       v(x.root + '/images/fallback/plan/thumb_default.png')
	})
	mut s := state()
	if s.warning {
		if !x.cookies_check(['_session_id']) {
			x.log.warning("no '_session_id' cookie set")
		}
		s.warning = false
	}
}

// post_items is items() with the posts() of a class: they emit post IDs.
fn (mut x Fantia) post_items(posts fn (Emit) !) ! {
	posts(fn [mut x] (post_id Value) ! {
		x.handle_post(post_id.str())!
	})!
}

fn (mut x Fantia) handle_post(post_id string) ! {
	post := x.get_post_data(post_id)!
	post.set('num', 0)

	contents := get_post_contents(post)!
	post.set('content_count', contents.len())
	post.set('content_num', 0)

	for content in contents.iter()! {
		files := x.process_content(post, content)!
		x.yield_directory(post)!

		if content.at('visible_status')! != v('visible') {
			x.log.warning("Unable to download '${content.get('visible_status')}' files from ${post.get('post_url')}#post-content-id-${content.get('id')}")
		}

		for file in files {
			post.update(file)
			post.set('num', post.get('num').int() + 1)
			url := file.get('file_url').str()
			text.nameext_from_url(post.get('content_filename').or_(v(url)).str(), post)
			x.yield_url(url, post)!
		}
	}

	post.set('content_num', post.get('content_num').int() + 1)
}

fn (mut x Fantia) pagination(url string, params Value, needle string, emit Emit) ! {
	params.set('page', 1)

	for {
		page := x.request(url, params: params)!.text()
		x.csrf_token(page)!

		target_ids := text.extract_iter(page, needle, '"')
		for target_id in target_ids {
			emit(v(target_id))!
		}

		if target_ids.len == 0 || target_ids.last() == '' {
			return
		}
		params.set('page', params.get('page').int() + 1)
	}
}

fn (mut x Fantia) csrf_token(first string) ! {
	mut page := first
	if page == '' {
		page = x.request(x.root + '/')!.text()
	}
	x.headers.set('X-CSRF-Token', text.extr(page, 'name="csrf-token" content="', '"'))
}

// get_post_data fetches and processes post data.
fn (mut x Fantia) get_post_data(post_id string) !Value {
	url := x.root + '/api/v1/posts/' + post_id
	resp := x.request_json(url, headers: x.headers)!.at('post')!
	tags := new_list()
	for t in resp.at('tags')!.iter()! {
		tags.push(t.at('name')!)
	}
	return value.dict({
		'post_id':           resp.at('id')!
		'post_url':          v('${x.root}/posts/${resp.at('id')!}')
		'post_title':        resp.at('title')!
		'comment':           resp.at('comment')!
		'rating':            resp.at('rating')!
		'posted_at':         resp.at('posted_at')!
		'date':              v(dt.parse(resp.at('posted_at')!, '%a, %d %b %Y %H:%M:%S %z'))
		'fanclub_id':        resp.at('fanclub', 'id')!
		'fanclub_user_id':   resp.at('fanclub', 'user', 'id')!
		'fanclub_user_name': resp.at('fanclub', 'user', 'name')!
		'fanclub_name':      resp.at('fanclub', 'name')!
		'fanclub_url':       v('${x.root}/fanclubs/${resp.at('fanclub', 'id')!}')
		'tags':              tags
		'_data':             resp
	})
}

fn get_post_contents(post Value) !Value {
	contents := post.at('_data', 'post_contents')!

	if url := post.at('_data', 'thumb', 'original') {
		contents.insert(0, value.dict({
			'id':             v('thumb')
			'title':          v('thumb')
			'category':       v('thumb')
			'download_uri':   url
			'visible_status': v('visible')
			'plan':           value.none_
		}))
	}

	return contents
}

fn (mut x Fantia) process_content(post Value, content Value) ![]Value {
	post.set('content_category', content.at('category')!)
	post.set('content_title', content.at('title')!)
	post.set('content_filename', content.get('filename').or_(v('')))
	post.set('content_id', content.at('id')!)
	post.set('content_comment', content.get('comment').or_(v('')))
	post.set('content_num', post.get('content_num').int() + 1)
	post.set('plan', content.at('plan')!.or_(x.empty_plan))

	mut files := []Value{}

	if content.has('post_content_photos') {
		for photo in content.get('post_content_photos').iter()! {
			files << value.dict({
				'file_id':  photo.at('id')!
				'file_url': photo.at('url', 'original')!
			})
		}
	}

	if content.has('download_uri') {
		mut url := content.get('download_uri')
		if url.idx(0)! == v('/') {
			url = v(x.root + url.str())
		}
		files << value.dict({
			'file_id':  content.at('id')!
			'file_url': url
		})
	}

	if content.get('category') == v('blog') && content.has('comment') {
		comment := content.get('comment')
		if !comment.is_str() {
			return value.new_error('TypeError', 'expected string or bytes-like object')
		}
		comment_json := util.json_loads(comment.s)!

		mut blog_text := ''
		for op in comment_json.get('ops').or_(new_list()).iter()! {
			insert := op.get('insert')
			if insert.is_str() {
				blog_text += insert.s
			} else if insert.has('fantiaImage') {
				img := insert.get('fantiaImage')
				files << value.dict({
					'file_id':  img.at('id')!
					'file_url': v(x.root + img.at('original_url')!.to_str()!)
				})
			}
		}
		post.set('blogpost_text', blog_text)

		if files.len == 0 && blog_text != '' && x.blog_text {
			title := content.at('title')!.or_(post.at('post_title')!)
			files << value.dict({
				'file_id':          content.at('id')!
				'file_url':         v('text:' + blog_text)
				'content_filename': v(title.str() + '.txt')
			})
		}
	} else {
		post.set('blogpost_text', '')
	}

	return files
}

// FantiaCreator extracts a Fantia creator's works.
struct FantiaCreator {
	Fantia
}

fn (mut x FantiaCreator) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		url := '${x.root}/fanclubs/${x.group(0)}/posts'
		x.pagination(url, new_dict(), 'class="link-block" href="/posts/', emit)!
	})!
}

// FantiaPost extracts media from a single Fantia post.
struct FantiaPost {
	Fantia
}

fn (mut x FantiaPost) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		x.csrf_token('')!
		emit(v(x.group(0)))!
	})!
}

// FantiaSupporting extracts free and paid supporting fanclubs for the current user.
struct FantiaSupporting {
	Fantia
}

fn (mut x FantiaSupporting) items() ! {
	url := x.root + '/mypage/users/plans'
	base := x.root + '/fanclubs/'
	data := value.dict({
		'_extractor': v('FantiaCreatorExtractor')
	})

	for plan_type in if x.has_group(0) { [x.group(0)] } else { ['not_free', 'free'] } {
		params := value.dict({
			'type': v(plan_type)
		})
		x.pagination(url, params, 'class="user-avatar" href="/fanclubs/', fn [mut x, base, data] (fanclub_id Value) ! {
			x.yield_queue(base + fanclub_id.str(), data)!
		})!
	}
}
