// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for kokonotsuba imageboards
module kokonotsuba

import gallery_dl.dt
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const family = extractor.new_family('kokonotsuba', [
	Instance{
		category: 'gurochan'
		pattern:  r'boards\.guro\.(?:st|cx)?'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'kokonotsuba'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'KokonotsubaThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} {title}']
		filename_fmt:  '{date} {file_name}.{extension}'
		archive_fmt:   '{board}_{thread}_{file_id}'
		pattern:       r'/([^/?#]+)/(?:uid:([^/?#]+)|koko\.php\?res=(\d+)(?:&page=(\d+))?)'
		example:       'https://boards.guro.st/BOARD/koko.php?res=12345'
		new:           fn () Site {
			return &KokonotsubaThread{}
		}
	},
	Class{
		...site
		name:        'KokonotsubaBoardExtractor'
		subcategory: 'board'
		pattern:     r'/([^/?#]+)(?:/(?:koko\.php\?page=)?(\d+))?'
		example:     'https://boards.guro.st/art/'
		new:         fn () Site {
			return &KokonotsubaBoard{}
		}
	},
]

// KokonotsubaThread is for kokonotsuba threads.
struct KokonotsubaThread {
	extractor.Extractor
}

fn (mut x KokonotsubaThread) items() ! {
	board := x.group(-4)
	mut thread_uid := x.group(-3)
	thread_ := x.group(-2)
	pnum := text.parse_int(x.group(-1), 1)

	if !x.has_group(-3) {
		url := '${x.root}/${board}/koko.php?res=${thread_}&page=${pnum}'
		page := x.request(url)!.text()
		thread_uid = text.extr(page, '_${thread_}" data-thread-uid="', '"')
	}

	base := '${x.root}/${board}/src/'
	needle := '<a href="' + base
	mut first := true
	x.pagination(board, thread_uid, pnum - 1, fn [mut x, mut first, board, thread_uid, thread_, base, needle] (post Value) ! {
		if first == true { // V bug: https://github.com/vlang/v/issues/36058
			first = false
			comment := value.slice(post.get_or('comment', '').str(), 0, 50)
			x.kwdict = value.dict({
				'board':      v(board)
				'thread':     if x.has_group(-2) {
					v(thread_)
				} else {
					post.get('parent_post_number')
				}
				'thread_uid': v(thread_uid)
				'title':      post.get('subject').or_(v(comment))
			})
		}

		files := post.pop('attachments')
		post.set('date', dt.parse_iso(post.get('timestamp')))
		post.set('count', files.len())
		x.yield_directory(post)!

		if files.truthy() { // assume 1 file per post
			post.update(files.idx(0)!)
			name := text.extr(post.at('html')!.str(), needle, '"')
			text.nameext_from_name(name, post)
			x.yield_url(base + name, post)!
		}
	})!
}

fn (mut x KokonotsubaThread) pagination(board string, thread_uid string, pnum i64, emit Emit) ! {
	url := '${x.root}/${board}/koko.php'
	params := value.dict({
		'mode':       v('module')
		'load':       v('postApi')
		'pageName':   v('thread')
		'thread_uid': v(thread_uid)
		'page':       v(pnum)
	})

	mut op := true
	for {
		data := x.request_json(url, params: params)!

		posts := data.at('posts')!
		if op {
			op = false
			emit(posts.idx(0)!)!
		}
		for i, post in posts.iter()! {
			if i > 0 {
				emit(post)!
			}
		}

		if data.at('post_count')!.compare(v(500))! <= 0 {
			break
		}
		params.set('page', params.get('page').int() + 1)
	}
}

// KokonotsubaBoard is for kokonotsuba boards.
struct KokonotsubaBoard {
	extractor.Extractor
}

fn (mut x KokonotsubaBoard) items() ! {
	board := x.group(-2)
	pnum := text.parse_int(x.group(-1), 1)
	base := '${x.root}/${board}/uid:'
	x.pagination(board, pnum - 1, fn [mut x, base] (thread_ Value) ! {
		thread_.set('_extractor', 'KokonotsubaThreadExtractor')
		x.yield_queue(base + thread_.at('thread_uid')!.str(), thread_)!
	})!
}

fn (mut x KokonotsubaBoard) pagination(board string, pnum i64, emit Emit) ! {
	url := '${x.root}/${board}/koko.php'
	params := value.dict({
		'mode':     v('module')
		'load':     v('postApi')
		'pageName': v('threads')
		'page':     v(pnum)
	})

	for {
		data := x.request_json(url, params: params)!

		for thread_ in data.at('threads')!.iter()! {
			emit(thread_)!
		}

		if data.at('thread_count')!.compare(data.at('threads_per_page')!)! < 0 {
			break
		}
		params.set('page', params.get('page').int() + 1)
	}
}
