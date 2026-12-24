// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hotleak.vip/
module hotleak

import gallery_dl.aes
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?hotleak\.vip'

// site is what the classes have in common.
const site = Class{
	category:      'hotleak'
	directory_fmt: ['{category}', '{creator}']
	filename_fmt:  '{creator}_{id}.{extension}'
	archive_fmt:   '{type}_{creator}_{id}'
	root:          'https://hotleak.vip'
}

pub const classes = [
	Class{
		...site
		name:        'HotleakPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(?!(?:hot|creators|videos|photos)(?:$|/))([^/]+)/(photo|video)/(\d+)'
		example:     'https://hotleak.vip/MODEL/photo/12345'
		new:         fn () Site {
			return &HotleakPost{}
		}
	},
	Class{
		...site
		name:        'HotleakCreatorExtractor'
		subcategory: 'creator'
		pattern:     base_pattern + '/(?!(?:hot|creators|videos|photos)(?:\$|/))([^/?#]+)/?\$'
		example:     'https://hotleak.vip/MODEL'
		new:         fn () Site {
			return &HotleakCreator{}
		}
	},
	Class{
		...site
		name:        'HotleakCategoryExtractor'
		subcategory: 'category'
		pattern:     base_pattern + r'/(hot|creators|videos|photos)(?:/?\?([^#]+))?'
		example:     'https://hotleak.vip/photos'
		new:         fn () Site {
			return &HotleakCategory{}
		}
	},
	Class{
		...site
		name:        'HotleakSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search(?:/?\?([^#]+))'
		example:     'https://hotleak.vip/search?search=QUERY'
		new:         fn () Site {
			return &HotleakSearch{}
		}
	},
]

// Hotleak is the base of the hotleak extractors.
struct Hotleak {
	extractor.Extractor
}

// HotleakSite is a site whose items() is post_items().
interface HotleakSite {
	Site
mut:
	// posts emits the relevant posts.
	posts(emit Emit) !
}

// post_items is upstream's HotleakExtractor.items().
fn post_items(mut s HotleakSite) ! {
	mut x := s.base()
	s.posts(fn [mut x] (post Value) ! {
		mut url := post.at('url')!.str()
		if !url.starts_with('ytdl:') {
			url = url.replace('/storage/storage/', '/storage/').replace('_thumb.', '.')
			post.set('url', url)
		}
		post.set('_http_expected_status', [v(404)])
		x.yield_directory(post)!
		x.yield_url(url, post)!
	})!
}

fn (mut x Hotleak) pagination(url string, query string, emit Emit) ! {
	params := text.parse_query(query)
	mut num := text.parse_int(params.get('page'), 1)

	for {
		params.set('page', num)
		page := x.request(url, params: params)!.text()
		if !page.contains('</article>') {
			return
		}

		for item in text.extract_iter(page, '<article class="movie-item', '</article>') {
			emit(v(text.extr(item, '<a href="', '"')))!
		}

		num++
	}
}

fn decode_video_url(url string) !string {
	// cut first and last 16 characters, reverse, base64 decode
	data := aes.a2b_base64(value.slice(url, 16, -16).reverse()) or {
		return value.new_error('Error', err.msg())
	}
	return text.decode_utf8(data)!
}

struct HotleakPost {
	Hotleak
mut:
	creator string
	type_   string
	id      string
}

fn (mut x HotleakPost) setup() ! {
	x.creator, x.type_, x.id = x.group(0), x.group(1), x.group(2)
}

fn (mut x HotleakPost) items() ! {
	post_items(mut x)!
}

fn (mut x HotleakPost) posts(emit Emit) ! {
	url := '${x.root}/${x.creator}/${x.type_}/${x.id}'
	mut page := x.request(url)!.text()
	page = text.extr(page, '<div class="movie-image thumb">', '</article>')
	data := value.dict({
		'id':      v(text.parse_int(x.id))
		'creator': v(x.creator)
		'type':    v(x.type_)
	})

	if x.type_ == 'photo' {
		file_url := text.extr(page, 'data-src="', '"')
		data.set('url', file_url)
		text.nameext_from_url(file_url, data)
	} else if x.type_ == 'video' {
		file_url := 'ytdl:' + decode_video_url(text.extr(text.unescape(page), '"src":"', '"'))!
		data.set('url', file_url)
		text.nameext_from_url(file_url, data)
		data.set('extension', 'mp4')
	}

	emit(data)!
}

struct HotleakCreator {
	Hotleak
mut:
	creator string
}

fn (mut x HotleakCreator) setup() ! {
	x.creator = x.group(0)
}

fn (mut x HotleakCreator) items() ! {
	post_items(mut x)!
}

fn (mut x HotleakCreator) posts(emit Emit) ! {
	url := '${x.root}/${x.creator}'
	x.pagination_posts(url, emit)!
}

fn (mut x HotleakCreator) pagination_posts(url string, emit Emit) ! {
	headers := {
		'X-Requested-With': 'XMLHttpRequest'
	}
	mut num := 1
	params := value.dict({
		'page': v(num)
	})

	for {
		response := x.request(url,
			headers:  headers
			params:   params
			notfound: x.cls.subcategory
		) or {
			exc := exception.get(err) or { return err }
			if !exc.kind.is_a(.http) {
				return err
			}
			if isnil(exc.response) {
				return value.new_error('AttributeError', "'NoneType' object has no attribute 'status_code'")
			}
			if exc.status == 429 {
				x.wait(until: v(exc.response.headers.get_or('X-RateLimit-Reset', '')))!
				continue
			}
			return err
		}

		posts := response.json()!
		if !posts.truthy() {
			return
		}

		data := value.dict({
			'creator': v(x.creator)
		})
		for post in posts.iter()! {
			data.set('id', text.parse_int(post.at('id')!))

			typ := post.at('type')!
			if typ == v(0) {
				image := post.at('image')!
				if !image.is_str() {
					return value.new_error('TypeError', 'can only concatenate str (not "${image.full_type_name()}") to str')
				}
				file_url := x.root + '/storage/' + image.s
				data.set('type', 'photo')
				data.set('url', file_url)
				text.nameext_from_url(file_url, data)
			} else if typ == v(1) {
				stream := post.at('stream_url_play')!
				if !stream.is_str() {
					return value.new_error('TypeError', "'${stream.full_type_name()}' object is not subscriptable")
				}
				file_url := 'ytdl:' + decode_video_url(stream.s)!
				data.set('type', 'video')
				data.set('url', file_url)
				text.nameext_from_url(file_url, data)
				data.set('extension', 'mp4')
			}

			emit(data)!
		}
		num++
		params.set('page', num)
	}
}

struct HotleakCategory {
	Hotleak
mut:
	category_ string
	params    string
}

fn (mut x HotleakCategory) setup() ! {
	x.category_, x.params = x.group(0), x.group(1)
}

fn (mut x HotleakCategory) items() ! {
	url := '${x.root}/${x.category_}'

	data := v({
		'_extractor': if x.category_ in ['hot', 'creators'] {
			'HotleakCreatorExtractor'
		} else {
			'HotleakPostExtractor'
		}
	})

	x.pagination(url, x.params, fn [mut x, data] (item Value) ! {
		x.yield_queue(item.str(), data)!
	})!
}

struct HotleakSearch {
	Hotleak
mut:
	params string
}

fn (mut x HotleakSearch) setup() ! {
	x.params = x.group(0)
}

fn (mut x HotleakSearch) items() ! {
	data := v({
		'_extractor': 'HotleakCreatorExtractor'
	})
	x.pagination(x.root + '/search', x.params, fn [mut x, data] (creator Value) ! {
		x.yield_queue(creator.str(), data)!
	})!
}
