// Copyright 2015-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.4chan.org/
module x4chan

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

// site is what the classes have in common.
const site = Class{
	category: '4chan'
}

pub const classes = [
	Class{
		...site
		name:          '_4chanThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} {title}']
		filename_fmt:  '{tim} {filename}.{extension}'
		archive_fmt:   '{board}_{thread}_{tim}'
		pattern:       r'(?:https?://)?boards\.4chan(?:nel)?\.org/([^/]+)/thread/(\d+)'
		example:       'https://boards.4channel.org/a/thread/12345/'
		new:           fn () Site {
			return &X4chanThread{}
		}
	},
	Class{
		...site
		name:        '_4chanBoardExtractor'
		subcategory: 'board'
		pattern:     r'(?:https?://)?boards\.4chan(?:nel)?\.org/([^/?#]+)/\d*$'
		example:     'https://boards.4channel.org/a/'
		new:         fn () Site {
			return &X4chanBoard{}
		}
	},
]

struct X4chanThread {
	extractor.Extractor
mut:
	board     string
	thread_id string
}

fn (mut x X4chanThread) setup() ! {
	x.board, x.thread_id = x.group(0), x.group(1)
}

fn (mut x X4chanThread) items() ! {
	url := 'https://a.4cdn.org/${x.board}/thread/${x.thread_id}.json'
	posts := x.request_json(url)!.at('posts')!
	op := posts.idx(0)!
	mut title := op.get('sub')
	if !title.truthy() {
		title = v(text.remove_html(op.at('com')!.or_(v('')).str()))
	}

	data := value.dict({
		'board':  v(x.board)
		'thread': v(x.thread_id)
		'title':  v(value.slice(text.unescape(title.str()), 0, 50))
	})

	x.yield_directory(data)!
	for post in posts.iter()! {
		if post.has('filename') {
			post.update(data)
			ext := post.at('ext')!.str()
			post.set('extension', value.slice(ext, 1))
			post.set('filename', text.unescape(post.at('filename')!.str()))
			post.set('_http_signature', value.func('_detect_null_byte', fn (args []Value) !Value {
				return detect_null_byte(args[0].to_bytes())
			}))
			x.yield_url('https://i.4cdn.org/${x.board}/${post.at('tim')!}${ext}', post)!
		}
	}
}

// detect_null_byte returns an error message if all bytes of a file signature are null.
fn detect_null_byte(signature []u8) Value {
	if signature.any(it != 0) {
		return v(true)
	}
	return v('File data consists of null bytes')
}

struct X4chanBoard {
	extractor.Extractor
mut:
	board string
}

fn (mut x X4chanBoard) setup() ! {
	x.board = x.group(0)
}

fn (mut x X4chanBoard) items() ! {
	threads := x.request_json('https://a.4cdn.org/${x.board}/threads.json')!

	for page in threads.iter()! {
		for thread_ in page.at('threads')!.iter()! {
			url := 'https://boards.4chan.org/${x.board}/thread/${thread_.at('no')!}/'
			thread_.set('page', page.at('page')!)
			thread_.set('_extractor', '_4chanThreadExtractor')
			x.yield_queue(url, thread_)!
		}
	}
}
