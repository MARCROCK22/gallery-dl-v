// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for http://www.poringa.net/
module poringa

import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?poringa\.net'

// site is what the classes have in common.
const site = Class{
	category:      'poringa'
	directory_fmt: ['{category}', '{user}', '{post_id}']
	filename_fmt:  '{post_id}_{title}_{num:>03}_{filename}.{extension}'
	archive_fmt:   '{post_id}_{num}'
	root:          'http://www.poringa.net'
}

pub const classes = [
	Class{
		...site
		name:        'PoringaPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/posts/imagenes/(\d+)'
		example:     'http://www.poringa.net/posts/imagenes/12345/TITLE.html'
		new:         fn () Site {
			return &PoringaPost{}
		}
	},
	Class{
		...site
		name:        'PoringaUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(\w+)$'
		example:     'http://www.poringa.net/USER'
		new:         fn () Site {
			return &PoringaUser{}
		}
	},
	Class{
		...site
		name:        'PoringaSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/buscar/\?&?q=([^&#]+)'
		example:     'http://www.poringa.net/buscar/?q=QUERY'
		new:         fn () Site {
			return &PoringaSearch{}
		}
	},
]

// PoringaSite is what PoringaExtractor.items() calls.
interface PoringaSite {
	Site
mut:
	posts(emit Emit) !
}

struct Poringa {
	extractor.Extractor
mut:
	item         string
	load_cookies bool
}

fn (mut x Poringa) setup() ! {
	x.item = x.group(0)
	x.load_cookies = true
}

fn (mut x Poringa) init() ! {
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		return x.checked_request(url, a)!
	}
}

// post_items is PoringaExtractor.items().
fn post_items(mut s PoringaSite) ! {
	mut x := s.base()
	s.posts(fn [mut x] (item Value) ! {
		post_id := item.str()
		url := '${x.root}/posts/imagenes/${post_id}'

		response := x.request(url) or {
			if !exception.is_a(err, .http) {
				return err
			}
			x.log.warning("Unable to fetch posts for '${post_id}' (${err.msg()})")
			return
		}

		if response.url.contains('/registro-login?') {
			x.log.warning("Private post '${post_id}'")
			return
		}

		page := response.text()
		title, pos := text.extract(page, 'property="og:title" content="', '"')

		mut user := ''
		if info := text.index(page, '<div class="main-info', pos) {
			user, _ = text.extract(page, 'href="http://www.poringa.net/', '"', info)
		}

		if user == '' {
			user = 'poringa'
		}

		if pos == 0 {
			return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
		}
		data := value.dict({
			'post_id':       item
			'title':         v(text.unescape(title))
			'user':          v(text.unquote(user))
			'_http_headers': v({
				'Referer': url
			})
		})

		main_post := text.extr(page, 'property="dc:content" role="main">', '</div>')
		urls := text.extract_iter(main_post, '<img class="imagen" border="0" src="', '"')
		data.set('count', urls.len)

		x.yield_directory(data)!
		for i, file_url in urls {
			data.set('num', i + 1)
			x.yield_url(file_url, text.nameext_from_url(file_url, data))!
		}
	})!
}

// checked_request is request() of upstream's class, which tries again after a page that says to wait.
fn (mut x Poringa) checked_request(url string, a RequestArgs) !&http.Response {
	if x.load_cookies {
		x.load_cookies = false
		x.cookies_update(x.cache('poringa._cookie_cache', fn () !Value {
			return new_list()
		}, mem: false)!)
	}

	for _ in 0 .. 5 {
		response := x.base_request(url, a)!
		if response.cookies.len() > 0 {
			// upstream reads them with another key, and never finds them
			x.cache_update('poringa._cookie_cache-None', extractor.cookie_jar(response.cookies))
		}
		if !response.content()!#[..600].bytestr().contains('<title>Please wait a few moments</title>') {
			return response
		}
		x.sleep(5.0, 'check')
	}
	return value.new_error('AttributeError', "'NoneType' object has no attribute '${if a.params.is_none() {
		'url'
	} else {
		'text'
	}}'")
}

fn (mut x Poringa) pagination(url string, params Value, emit Emit) ! {
	post := re.re(classes[0].pattern)

	for p := 1; true; p++ {
		params.set('p', int(p))
		page := x.request(url, params: params)!.text()

		posts_ids := util.unique(post.findall(page))
		for post_id in posts_ids {
			emit(v(post_id))!
		}

		if posts_ids.len < 19 {
			return
		}
	}
}

// PoringaPost is for posts on poringa.net.
struct PoringaPost {
	Poringa
}

fn (mut x PoringaPost) items() ! {
	post_items(mut x)!
}

fn (mut x PoringaPost) posts(emit Emit) ! {
	emit(v(x.item))!
}

struct PoringaUser {
	Poringa
}

fn (mut x PoringaUser) items() ! {
	post_items(mut x)!
}

fn (mut x PoringaUser) posts(emit Emit) ! {
	url := x.root + '/buscar/'
	params := v({
		'q': x.item
	})
	x.pagination(url, params, emit)!
}

struct PoringaSearch {
	Poringa
}

fn (mut x PoringaSearch) items() ! {
	post_items(mut x)!
}

fn (mut x PoringaSearch) posts(emit Emit) ! {
	url := x.root + '/buscar/'
	params := v({
		'q': x.item
	})
	x.pagination(url, params, emit)!
}
