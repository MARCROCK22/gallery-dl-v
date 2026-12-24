// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://gelbooru.com/
module gelbooru

import gallery_dl.aes
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.extractor.gelbooru_v02
import gallery_dl.text
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?gelbooru\.com/(?:index\.php)?\?'

// site is what the classes have in common.
const site = Class{
	category:     'gelbooru'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	root:         'https://gelbooru.com'
}

pub const classes = [
	Class{
		...site
		name:          'GelbooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + 'page=post&s=list&tags=([^&#]*)'
		example:       'https://gelbooru.com/index.php?page=post&s=list&tags=TAG'
		new:           fn () Site {
			return &GelbooruTag{}
		}
	},
	Class{
		...site
		name:          'GelbooruPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       base_pattern + r'page=pool&s=show&id=(\d+)'
		example:       'https://gelbooru.com/index.php?page=pool&s=show&id=12345'
		new:           fn () Site {
			return &GelbooruPool{}
		}
	},
	Class{
		...site
		name:          'GelbooruFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'favorites', '{favorite_id}']
		archive_fmt:   'f_{favorite_id}_{id}'
		pattern:       base_pattern + r'page=favorites&s=view&id=(\d+)'
		example:       'https://gelbooru.com/index.php?page=favorites&s=view&id=12345'
		new:           fn () Site {
			return &GelbooruFavorite{}
		}
	},
	Class{
		...site
		name:        'GelbooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'(?=(?:[^#]+&)?page=post(?:&|#|$))(?=(?:[^#]+&)?s=view(?:&|#|$))(?:[^#]+&)?id=(\d+)'
		example:     'https://gelbooru.com/index.php?page=post&s=view&id=12345'
		new:         fn () Site {
			return &GelbooruPost{}
		}
	},
	Class{
		...site
		name:         'GelbooruRedirectExtractor'
		subcategory:  'redirect'
		filename_fmt: '{filename}.{extension}'
		pattern:      r'(?:https?://)?(?:www\.)?gelbooru\.com/redirect\.php\?s=([^&#]+)'
		example:      'https://gelbooru.com/redirect.php?s=BASE64'
		new:          fn () Site {
			return &GelbooruRedirect{}
		}
	},
]

// Gelbooru is what the extractors for gelbooru have in common
struct Gelbooru {
	gelbooru_v02.GelbooruV02
mut:
	offset int
}

@[params]
struct ApiArgs {
	key string = 'post' // '' for the whole response
	log bool
}

fn (mut x Gelbooru) api_request(params Value, a ApiArgs) !Value {
	if !params.has('s') {
		params.set('s', 'post')
	}

	params.set('api_key', x.api_key)
	params.set('user_id', x.user_id)

	url := x.root + '/index.php?page=dapi&q=index&json=1'
	data := x.request_json(url, params: params) or {
		if exc := exception.get(err) {
			if exc.status == 401 {
				return exception.auth_required(["'api-key' & 'user-id'"], resource: 'the API')
			}
		}
		return err
	}

	if a.key == '' {
		return data
	}

	posts := data.at(a.key) or {
		if exception.name(err) != 'KeyError' {
			return err
		}
		if a.log {
			x.log.error("Incomplete API response (missing '${a.key}')")
			x.log.debug('${data}')
		}
		return new_list()
	}

	return if posts.is_list() { posts } else { v([posts]) }
}

fn (mut x Gelbooru) pagination(params Value, emit Emit) ! {
	mut page := x.page_start
	params.set('pid', page)
	params.set('limit', x.per_page)
	limit := x.per_page / 2
	mut pid := false
	mut search := ''

	if params.has('tags') {
		mut tags := text.split_ws(params.get('tags').str())
		mut op := '<'
		mut id := false

		for tag in tags {
			if tag.starts_with('sort:') {
				if tag == 'sort:id:asc' {
					op = '>'
				} else if tag == 'sort:id' || tag.starts_with('sort:id:') {
					op = '<'
				} else {
					pid = true
				}
			} else if tag.starts_with('id:') {
				id = true
			}
		}

		if !pid {
			if id {
				tag := 'id:' + op
				tags = tags.filter(!it.starts_with(tag))
			}
			search = '${tags.join(' ')} id:${op}'
		}
	}

	for {
		posts := x.api_request(params)!

		for post in posts.arr() {
			emit(post)!
		}

		if posts.len() < limit {
			return
		}

		if pid {
			page++
			params.set('pid', page)
		} else {
			if !params.has('tags') {
				// of a post ID
				return value.new_error('UnboundLocalError',
					"local variable 'tags' referenced before assignment")
			}
			params.delete('pid')
			params.set('tags', search + posts.idx(-1)!.at('id')!.str())
		}
	}
}

fn (mut x Gelbooru) pagination_html(params Value, emit Emit) ! {
	url := x.root + '/index.php'
	mut pid := x.offset
	params.set('pid', pid)

	data := new_dict()
	for {
		page := x.request(url, params: params)!.text()

		ids := text.extract_iter(page, '" id="p', '"')
		for id in ids {
			data.set('id', id)
			for post in x.api_request(data)!.arr() {
				emit(post)!
			}
		}

		if ids.len < x.per_page {
			return
		}
		pid += x.per_page
		params.set('pid', pid)
	}
}

fn (mut x Gelbooru) file_url(post Value) !Value {
	url := post.at('file_url')!.as_str('endswith')!
	if url.ends_with('.webm') || url.ends_with('.mp4') {
		post.set('_fallback', [url])
		md5 := post.at('md5')!.as_str('__getitem__')!
		root := text.root_from_url(post.at('preview_url')!.as_str('startswith')!)
		return v('${root}/images/${value.slice(md5, 0, 2)}/${value.slice(md5, 2, 4)}/${md5}.webm')
	}
	return v(url)
}

fn (mut x Gelbooru) notes(post Value, page string) ! {
	notes_data := text.extr(page, '<section id="notes"', '</section>')
	if notes_data == '' {
		return
	}

	notes := new_list()
	post.set('notes', notes)
	for note in text.extract_iter(notes_data, '<article', '</article>') {
		data := new_dict()
		data.set('width', text.extract_value(note, 'data-width="', '"').to_int()!)
		data.set('height', text.extract_value(note, 'data-height="', '"').to_int()!)
		data.set('x', text.extract_value(note, 'data-x="', '"').to_int()!)
		data.set('y', text.extract_value(note, 'data-y="', '"').to_int()!)
		data.set('body', text.extract_value(note, 'data-body="', '"'))
		notes.push(data)
	}
}

fn (mut x Gelbooru) skip_offset(num int) int {
	x.offset += num
	return num
}

// Extractor for images from gelbooru.com based on search-tags
struct GelbooruTag {
	Gelbooru
}

fn (mut x GelbooruTag) items() ! {
	booru.items(mut x)!
}

fn (mut x GelbooruTag) posts(emit Emit) ! {
	x.pagination(x.tag_params(), emit)!
}

// Extractor for gelbooru pools
struct GelbooruPool {
	Gelbooru
mut:
	pool_id string
	params  Value
}

fn (mut x GelbooruPool) setup() ! {
	x.Gelbooru.setup()!
	x.pool_id = x.group(-1)
}

fn (mut x GelbooruPool) init() ! {
	x.Gelbooru.init()!
	x.per_page = 45
}

fn (mut x GelbooruPool) items() ! {
	booru.items(mut x)!
}

fn (mut x GelbooruPool) skip_files(num int) !int {
	return x.skip_offset(num)
}

fn (mut x GelbooruPool) metadata() !Value {
	url := x.root + '/index.php'
	x.params = dict({
		'page': v('pool')
		's':    v('show')
		'id':   v(x.pool_id)
	})
	page := x.request(url, params: x.params)!.text()

	name := text.extr(page, '<h3>Now Viewing: ', '</h3>')
	if name == '' {
		return exception.not_found('pool')
	}

	return dict({
		'pool':      v(text.parse_int(x.pool_id))
		'pool_name': v(text.unescape(name))
	})
}

fn (mut x GelbooruPool) posts(emit Emit) ! {
	x.pagination_html(x.params, emit)!
}

// Extractor for gelbooru favorites
struct GelbooruFavorite {
	Gelbooru
mut:
	favorite_id string
}

fn (mut x GelbooruFavorite) items() ! {
	booru.items(mut x)!
}

fn (mut x GelbooruFavorite) skip_files(num int) !int {
	return x.skip_offset(num)
}

fn (mut x GelbooruFavorite) metadata() !Value {
	x.favorite_id = x.group(-1)
	return dict({
		'favorite_id': v(text.parse_int(x.favorite_id))
	})
}

fn (mut x GelbooruFavorite) posts(emit Emit) ! {
	// get number of favorites
	params := dict({
		's':     v('favorite')
		'id':    v(x.favorite_id)
		'limit': v('2')
	})
	data := x.api_request(params, key: '', log: true)!

	count := data.at('@attributes', 'count')!
	x.log.debug('API reports ${count} favorite entries')

	favs := data.at('favorite')!
	mut order := -1
	if ascending := is_ascending(favs) {
		order = if ascending { 1 } else { -1 }
		x.log.debug('API yields favorites in ${if ascending { 'a' } else { 'de' }}scending order')
	} else {
		if exception.name(err) !in ['IndexError', 'KeyError'] {
			return err
		}
		x.log.debug('Error when determining API favorite order (${exception.name(err)}: ${err.msg()})')
	}

	order_favs := x.config('order-posts')
	if order_favs.truthy() && order_favs.idx(0)!.str() in ['r', 'a'] {
		x.log.debug('Returning them in reverse')
		order = -order
	}

	if order < 0 {
		x.pagination(params, emit)!
		return
	}
	if !count.is_int() {
		return value.new_error('TypeError', "unsupported operand type(s) for -: '${count.type_name()}' and 'int'")
	}
	x.pagination_reverse(params, count.int(), emit)!
}

fn is_ascending(favs Value) !bool {
	return favs.idx(0)!.at('id')!.compare(favs.idx(1)!.at('id')!)! < 0
}

fn (mut x GelbooruFavorite) pagination(params Value, emit Emit) ! {
	mut pnum := x.offset / x.per_page
	mut skip := x.offset % x.per_page

	params.set('pid', pnum)
	params.set('limit', x.per_page)

	for {
		favs := x.api_request(params, key: 'favorite')!.arr()

		if favs.len == 0 {
			return
		}

		x.favorites(favs#[skip..], emit)!
		skip = 0

		pnum++
		params.set('pid', pnum)
	}
}

fn (mut x GelbooruFavorite) pagination_reverse(params Value, count i64, emit Emit) ! {
	// Python's divmod(count-1, self.per_page)
	last := ((count - 1) % x.per_page + x.per_page) % x.per_page
	mut pnum := (count - 1 - last) / x.per_page
	mut offset := i64(x.offset)
	if offset > last {
		// page number change
		offset -= last
		diff := (offset - 1) / x.per_page
		offset = (offset - 1) % x.per_page
		pnum -= diff + 1
	}
	mut skip := int(offset)

	params.set('pid', pnum)
	params.set('limit', x.per_page)

	for {
		favs := x.api_request(params, key: 'favorite')!.arr().reverse()

		x.favorites(favs#[skip..], emit)!
		skip = 0

		pnum--
		params.set('pid', pnum)
		if pnum < 0 {
			return
		}
	}
}

// favorites emits the posts of entries of the list of favorites.
fn (mut x GelbooruFavorite) favorites(favs []Value, emit Emit) ! {
	for fav in favs {
		posts := x.api_request(dict({
			'id': fav.at('favorite')!
		}))!
		for post in posts.arr() {
			post.set('date_favorited', dt.parse_ts(fav.at('added')!))
			emit(post)!
		}
	}
}

// Extractor for single images from gelbooru.com
struct GelbooruPost {
	Gelbooru
}

fn (mut x GelbooruPost) items() ! {
	booru.items(mut x)!
}

fn (mut x GelbooruPost) posts(emit Emit) ! {
	x.pagination(dict({
		'id': v(x.group(-1))
	}), emit)!
}

struct GelbooruRedirect {
	extractor.Extractor
mut:
	url_base64 string
}

fn (mut x GelbooruRedirect) setup() ! {
	x.url_base64 = x.group(0)
}

fn (mut x GelbooruRedirect) items() ! {
	url := text.ensure_http_scheme(expr.decode(aes.a2b_base64(x.url_base64)!.bytestr(),
		'utf-8', 'strict')!)
	data := dict({
		'_extractor': v('GelbooruPostExtractor')
	})
	x.yield_queue(url, data)!
}
