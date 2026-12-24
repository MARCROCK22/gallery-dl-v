// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://arca.live/
module arcalive

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Extractor, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?arca\.live'

// site is what the classes have in common.
const site = Class{
	category:         'arcalive'
	root:             'https://arca.live'
	useragent:        'net.umanle.arca.android.playstore/0.9.75'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'ArcalivePostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{boardSlug}']
		filename_fmt:  '{id}_{num}{title:? //[b:230]}.{extension}'
		archive_fmt:   '{id}_{num}'
		pattern:       base_pattern + r'/b/(?:\w+)/(\d+)'
		example:       'https://arca.live/b/breaking/123456789'
		new:           fn () Site {
			return &ArcalivePost{}
		}
	},
	Class{
		...site
		name:        'ArcaliveBoardExtractor'
		subcategory: 'board'
		pattern:     base_pattern + r'/b/([^/?#]+)/?(?:\?([^#]+))?$'
		example:     'https://arca.live/b/breaking'
		new:         fn () Site {
			return &ArcaliveBoard{}
		}
	},
	Class{
		...site
		name:        'ArcaliveUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/u/@([^/?#]+)/?(?:\?([^#]+))?$'
		example:     'https://arca.live/u/@USER'
		new:         fn () Site {
			return &ArcaliveUser{}
		}
	},
]

struct Arcalive {
	Extractor
mut:
	api   &ArcaliveAPI = unsafe { nil }
	board string
}

// ArticleSite is a site whose items() is article_items().
interface ArticleSite {
	Site
mut:
	arcalive() &Arcalive
	articles(emit Emit) !
}

fn (mut x Arcalive) arcalive() &Arcalive {
	return unsafe { &x }
}

fn (mut x Arcalive) init() ! {
	x.api = new_api(mut x.base())
}

// article_items is ArcaliveExtractor.items().
fn article_items(mut s ArticleSite) ! {
	mut x := s.arcalive()
	s.articles(fn [mut x] (article Value) ! {
		article.set('_extractor', 'ArcalivePostExtractor')
		board := v(x.board).or_(article.get('boardSlug')).or_(v('breaking'))
		url := '${x.root}/b/${board}/${article.at('id')!}'
		x.yield_queue(url, article)!
	})!
}

// ArcalivePost is for an arca.live post.
struct ArcalivePost {
	Arcalive
mut:
	emoticons     bool
	gifs          bool
	gifs_fallback bool
}

fn (mut x ArcalivePost) items() ! {
	x.emoticons = x.config('emoticons', v(false)).truthy()
	gifs := x.config('gifs', v(true))
	x.gifs = gifs.truthy()
	if x.gifs {
		x.gifs_fallback = gifs != v('check')
	}

	post := x.api.post(x.group(0))!
	files := x.extract_files(post)!

	post.set('count', files.len)
	created_at := post.at('createdAt')!
	if !created_at.is_str() {
		return value.new_error('TypeError', "'${created_at.type_name()}' object is not subscriptable")
	}
	post.set('date', dt.parse_iso(value.slice(created_at.s, 0, 19)))
	post_url := '${x.root}/b/${post.at('boardSlug')!}/${post.at('id')!}'
	post.set('post_url', post_url)
	post.set('_http_headers', {
		'Referer': post_url + '?p=1'
	})

	x.yield_directory(post)!
	for i, file in files {
		post.set('num', i + 1)
		post.update(file)
		url := file.at('url')!.str()
		x.yield_url(url, text.nameext_from_url(url, post))!
	}
}

fn (mut x ArcalivePost) extract_files(post Value) ![]Value {
	mut files := []Value{}

	content := post.at('content')!
	if !content.is_str() {
		return value.new_error('TypeError', 'expected string or bytes-like object')
	}
	for m in re.re(r'<(?:img|vide(o)) ([^>]+)').findall_groups(content.s) {
		video, media := m[0], m[1]
		if !x.emoticons && media.contains('class="arca-emoticon"') {
			continue
		}

		mut src := text.extr(media, 'data-originalurl="', '"')
		if src == '' {
			src = text.extr(media, 'src="', '"')
		}
		if src == '' {
			continue
		}

		mut query := ''
		src, _, query = text.partition(text.unescape(src), '?')
		if src in ['', '/'] {
			return value.new_error('IndexError', 'string index out of range')
		}
		mut url := src
		if src[0] == `/` {
			if src[1] == `/` {
				url = 'https:' + src.replace_once('//ac-p.namu', '//ac-o.namu')
			} else {
				url = x.root + src
			}
		}

		mut fallback := []string{}
		query = '?type=orig&' + query
		orig := text.extr(media, 'data-orig="', '"')
		if orig != '' {
			path, _, ext := text.rpartition(url, '.')
			if ext != orig {
				fallback = [url + query]
				url = path + '.' + orig
			}
		} else if video != '' && x.gifs {
			path, _, _ := text.rpartition(url, '.')
			url_gif := path + '.gif'
			if x.gifs_fallback {
				fallback = [url + query]
				url = url_gif
			} else {
				response := x.request(url_gif + query, method: 'HEAD', fatal: .no)!
				if response.status < 400 {
					fallback = [url + query]
					url = url_gif
				}
			}
		}

		files << value.dict({
			'url':       v(url + query)
			'width':     v(text.parse_int(text.extr(media, 'width="', '"')))
			'height':    v(text.parse_int(text.extr(media, 'height="', '"')))
			'_fallback': v(fallback)
		})
	}

	return files
}

// ArcaliveBoard is for an arca.live board's posts.
struct ArcaliveBoard {
	Arcalive
}

fn (mut x ArcaliveBoard) items() ! {
	article_items(mut x)!
}

fn (mut x ArcaliveBoard) articles(emit Emit) ! {
	x.board = x.group(0)
	params := text.parse_query(x.group(1))
	x.api.board(x.board, params, emit)!
}

// ArcaliveUser is for an arca.live users's posts.
struct ArcaliveUser {
	Arcalive
}

fn (mut x ArcaliveUser) items() ! {
	article_items(mut x)!
}

fn (mut x ArcaliveUser) articles(emit Emit) ! {
	x.board = ''
	params := text.parse_query(x.group(1))
	x.api.user_posts(text.unquote(x.group(0)), params, emit)!
}

@[heap]
struct ArcaliveAPI {
	root string
mut:
	extractor &Extractor
}

fn new_api(mut extr Extractor) &ArcaliveAPI {
	extr.session.headers.set('X-Device-Token', util.generate_token(64))
	return &ArcaliveAPI{
		extractor: extr
		root:      extr.root + '/api/app'
	}
}

fn (mut a ArcaliveAPI) board(board_slug string, params Value, emit Emit) ! {
	endpoint := '/list/channel/' + board_slug
	a.pagination(endpoint, params, 'articles', emit)!
}

fn (mut a ArcaliveAPI) post(post_id string) !Value {
	endpoint := '/view/article/breaking/' + post_id
	return a.call(endpoint, value.none_)!
}

fn (mut a ArcaliveAPI) user_posts(username string, params Value, emit Emit) ! {
	endpoint := '/list/channel/breaking'
	params.set('target', 'nickname')
	params.set('keyword', username)
	a.pagination(endpoint, params, 'articles', emit)!
}

fn (mut a ArcaliveAPI) call(endpoint string, params Value) !Value {
	url := a.root + endpoint
	response := a.extractor.request(url, params: params)!

	data := response.json()!
	if response.status == 200 {
		return data
	}

	a.extractor.log.debug('Server response: ${data}')
	mut msg := 'API request failed'
	message := data.get('message')
	if message.truthy() {
		msg += ': ' + message.to_str()!
	}
	return exception.abort(msg)
}

fn (mut a ArcaliveAPI) pagination(endpoint string, params Value, key string, emit Emit) ! {
	for {
		data := a.call(endpoint, params)!

		posts := data.get(key)
		if !posts.truthy() {
			break
		}
		for post in posts.iter()! {
			emit(post)!
		}

		next := data.at('next')!
		next.iter()! // a TypeError if it is None
		params.update(next)
	}
}
