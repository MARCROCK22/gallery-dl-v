// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for FoolFuuka 4chan archives
module foolfuuka

import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const family = extractor.new_family('foolfuuka', [
	Instance{
		category: '4plebs'
		root:     'https://archive.4plebs.org'
		pattern:  r'(?:archive\.)?4plebs\.org'
	},
	Instance{
		category: 'archivedmoe'
		root:     'https://archived.moe'
		pattern:  r'archived\.moe'
	},
	Instance{
		category: 'archiveofsins'
		root:     'https://archiveofsins.com'
		pattern:  r'(?:www\.)?archiveofsins\.com'
	},
	Instance{
		category: 'b4k'
		root:     'https://arch.b4k.dev'
		pattern:  r'arch\.b4k\.(?:dev|co)'
	},
	Instance{
		category: 'desuarchive'
		root:     'https://desuarchive.org'
		pattern:  r'desuarchive\.org'
	},
	Instance{
		category: 'fireden'
		root:     'https://boards.fireden.net'
		pattern:  r'boards\.fireden\.net'
	},
	Instance{
		category: 'palanq'
		root:     'https://archive.palanq.win'
		pattern:  r'archive\.palanq\.win'
	},
	Instance{
		category: 'rbt'
		root:     'https://rbt.asia'
		pattern:  r'(?:rbt\.asia|(?:archive\.)?rebeccablacktech\.com)'
	},
	Instance{
		category: 'thebarchive'
		root:     'https://thebarchive.com'
		pattern:  r'thebarchive\.com'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'foolfuuka'
	filename_fmt: '{timestamp_ms} {filename_media}.{extension}'
	archive_fmt:  '{board[shortname]}_{num}_{timestamp}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'FoolfuukaThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board[shortname]}', '{thread_num} {title|comment[:50]}']
		pattern:       r'/([^/?#]+)/thread/(\d+)'
		example:       'https://archived.moe/a/thread/12345/'
		new:           fn () Site {
			return &FoolfuukaThread{}
		}
	},
	Class{
		...site
		name:        'FoolfuukaBoardExtractor'
		subcategory: 'board'
		pattern:     r'/([^/?#]+)(?:/(?:page/)?(\d*))?$'
		example:     'https://archived.moe/a/'
		new:         fn () Site {
			return &FoolfuukaBoard{}
		}
	},
	Class{
		...site
		name:             'FoolfuukaSearchExtractor'
		subcategory:      'search'
		directory_fmt:    ['{category}', 'search', '{search}']
		request_interval: '0.5-1.5'
		pattern:          '/([^/?#]+)/search((?:/[^/?#]+/[^/?#]+)+)'
		example:          'https://archived.moe/_/search/text/QUERY/'
		new:              fn () Site {
			return &FoolfuukaSearch{}
		}
	},
	Class{
		...site
		name:          'FoolfuukaGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{board}', 'gallery']
		pattern:       r'/([^/?#]+)/gallery(?:/(\d+))?'
		example:       'https://archived.moe/a/gallery'
		new:           fn () Site {
			return &FoolfuukaGallery{}
		}
	},
]

// FoolfuukaSite is a site whose items() is items().
interface FoolfuukaSite {
	Site
mut:
	// metadata returns general metadata.
	metadata() !Value
	// posts emits all relevant posts.
	posts(emit Emit) !
	// remote resolves a remote media link.
	remote(board string, media Value) !Value
}

struct Foolfuuka {
	extractor.Extractor
mut:
	remote_direct  bool
	fixup_redirect bool
}

fn (mut x Foolfuuka) setup() ! {
	if x.category == 'b4k' {
		x.remote_direct = true
	} else if x.category == 'archivedmoe' {
		x.referer = false
		x.fixup_redirect = true
	}
}

fn items(mut s FoolfuukaSite) ! {
	mut x := s.base()
	x.yield_directory(s.metadata()!)!
	s.posts(fn [mut s, mut x] (post Value) ! {
		media := post.get('media')
		if !media.truthy() {
			return
		}
		board := post.at('board')!.at('shortname')!
		mut link := media.at('media_link')!

		if !link.truthy() && media.has('remote_media_link') {
			link = s.remote(board.str(), media)!
		}
		mut url := if link.truthy() { link.str() } else { '' }
		if url.starts_with('/') {
			url = x.root + url
		}

		filename, _, extension := text.rpartition(media.at('media')!.as_str('rpartition')!, '.')
		post.set('filename', filename)
		post.set('extension', extension)
		filename_media, _, _ := text.rpartition(media.at('media_filename')!.as_str('rpartition')!,
			'.')
		post.set('filename_media', filename_media)
		timestamp, _, _ := text.rpartition(media.at('media_orig')!.as_str('rpartition')!, '.')
		post.set('timestamp_ms', text.parse_int(timestamp))
		x.yield_url(url, post)!
	})!
}

// These boards link directly to i.4cdn.org: redirect to warosu or 4plebs instead.
const board_domains = {
	'3':   'warosu.org'
	'biz': 'warosu.org'
	'ck':  'warosu.org'
	'diy': 'warosu.org'
	'fa':  'warosu.org'
	'ic':  'warosu.org'
	'jp':  'warosu.org'
	'lit': 'warosu.org'
	'sci': 'warosu.org'
	'tg':  'archive.4plebs.org'
}

fn (mut x Foolfuuka) remote(board string, media Value) !Value {
	if x.remote_direct {
		return media.at('remote_media_link')!
	}

	if board in ['wsg', 'gif'] {
		return v('https://i.4cdn.org/${board}/${media.at('media_orig')!}')
	}
	page := x.request(media.at('remote_media_link')!.str())!.text()
	mut url := text.extr(page, 'http-equiv="Refresh" content="0; url=', '"')

	if url.starts_with('https://thebarchive.com/') {
		// '.webm' -> '.web' (#5116)
		if url.ends_with('.webm') {
			url = url[..url.len - 1]
		}
	} else if x.fixup_redirect {
		// update redirect domain or filename (#7652)
		path, _, filename := text.rpartition(url, '/')

		if domain := board_domains[board] {
			url = 'https://${domain}/${board}/full_image/${filename}'
		} else if path.contains('b4k.') || path.contains('desuarchive.') || path.contains('palanq.') {
			// if it's one of these archives, slice the name
			name, _, ext := text.rpartition(filename, '.')
			if name.len_utf8() > 13 {
				url = '${path}/${value.slice(name, 0, 13)}.${ext}'
			}
		}
	}

	return v(url)
}

struct FoolfuukaThread {
	Foolfuuka
mut:
	board     string
	thread_id string
	data      Value
}

fn (mut x FoolfuukaThread) setup() ! {
	x.Foolfuuka.setup()!
	x.board, x.thread_id = x.group(-2), x.group(-1)
}

fn (mut x FoolfuukaThread) items() ! {
	items(mut x)!
}

fn (mut x FoolfuukaThread) metadata() !Value {
	url := x.root + '/_/api/chan/thread/'
	params := {
		'board': x.board
		'num':   x.thread_id
	}
	x.data = x.request_json(url, params: v(params))!.at(x.thread_id)!
	return x.data.at('op')!
}

fn (mut x FoolfuukaThread) posts(emit Emit) ! {
	op := x.data.at('op')!
	posts := x.data.get('posts')
	mut sorted := []Value{cap: posts.len()}
	if posts.truthy() {
		if !posts.is_dict() {
			return value.new_error('AttributeError', "'${posts.type_name()}' object has no attribute 'values'")
		}
		// by timestamp; posts with the same one stay in order
		for post in posts.values() {
			timestamp := post.at('timestamp')!
			mut i := sorted.len
			for i > 0 {
				if timestamp.compare(sorted[i - 1].at('timestamp')!)! >= 0 {
					break
				}
				i--
			}
			sorted.insert(i, post)
		}
	}

	emit(op)!
	for post in sorted {
		emit(post)!
	}
}

struct FoolfuukaBoard {
	Foolfuuka
mut:
	board string
	page  string
}

fn (mut x FoolfuukaBoard) setup() ! {
	x.Foolfuuka.setup()!
	x.board, x.page = x.group(-2), x.group(-1)
}

fn (mut x FoolfuukaBoard) items() ! {
	index_base := '${x.root}/_/api/chan/index/?board=${x.board}&page='
	thread_base := '${x.root}/${x.board}/thread/'

	mut pnum := text.parse_int(x.page, 1)
	for {
		response := x.request(index_base + pnum.str())!
		threads := response.json() or { value.none_ }

		if !threads.truthy() {
			return
		}
		if !threads.is_dict() {
			return value.new_error('AttributeError', "'${threads.type_name()}' object has no attribute 'items'")
		}

		for num, thread_ in threads.items() {
			url := thread_base + num
			thread_.set('url', url)
			thread_.set('_extractor', 'FoolfuukaThreadExtractor')
			x.yield_queue(url, thread_)!
		}

		if x.page != '' {
			return
		}
		pnum++
	}
}

struct FoolfuukaSearch {
	Foolfuuka
mut:
	params Value
}

fn (mut x FoolfuukaSearch) setup() ! {
	x.Foolfuuka.setup()!
	x.params = new_dict()

	mut key := ''
	for arg in x.group(-1).split('/') {
		if key != '' {
			x.params.set(key, text.unescape(arg))
			key = ''
		} else {
			key = arg
		}
	}

	board := x.group(-2)
	if board != '_' {
		x.params.set('boards', board)
	}
}

fn (mut x FoolfuukaSearch) items() ! {
	items(mut x)!
}

fn (mut x FoolfuukaSearch) metadata() !Value {
	return value.dict({
		'search': x.params.get_or('text', '')
	})
}

fn (mut x FoolfuukaSearch) posts(emit Emit) ! {
	url := x.root + '/_/api/chan/search/'
	params := x.params.copy()
	mut page := text.parse_int(params.get('page'), 1)
	params.set('page', page)
	if !params.has('filter') {
		params.set('filter', 'text')
	}

	for {
		data := x.request_json(url, params: params) or {
			if value.error_name(err) == 'JSONDecodeError' {
				return
			}
			return err
		}

		posts := if data.is_dict() {
			if data.get('error').truthy() {
				return
			}
			data.at('0')!.at('posts')!
		} else if data.is_list() {
			data.idx(0)!.at('posts')!
		} else {
			return
		}

		for post in posts.iter()! {
			emit(post)!
		}
		if posts.len() <= 3 {
			return
		}
		page++
		params.set('page', page)
	}
}

struct FoolfuukaGallery {
	Foolfuuka
mut:
	board string
}

fn (mut x FoolfuukaGallery) items() ! {
	items(mut x)!
}

fn (mut x FoolfuukaGallery) metadata() !Value {
	x.board = x.group(-2)
	return value.dict({
		'board': v(x.board)
	})
}

fn (mut x FoolfuukaGallery) posts(emit Emit) ! {
	base := '${x.root}/_/api/chan/gallery/?board=${x.board}&page='

	if x.has_group(-1) {
		for post in x.request_json(base + x.group(-1))!.iter()! {
			emit(post)!
		}
		return
	}
	for pnum := 1; true; pnum++ {
		posts := x.request_json(base + pnum.str())!
		if !posts.truthy() {
			return
		}
		for post in posts.iter()! {
			emit(post)!
		}
	}
}
