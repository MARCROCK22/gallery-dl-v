// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for vichan imageboards
module vichan

import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

const family = extractor.new_family('vichan', [
	Instance{
		category: '8kun'
		root:     'https://8kun.top'
		pattern:  r'8kun\.top'
	},
	Instance{
		category: 'smugloli'
		pattern:  r'smuglo(?:\.li|li\.net)'
	},
	Instance{
		category: 'gurochan'
		root:     'https://boards.guro.cx'
		pattern:  r'boards\.guro\.cx'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'vichan'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'VichanThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} {title}']
		filename_fmt:  '{time}{num:?-//} {filename}.{extension}'
		archive_fmt:   '{board}_{thread}_{tim}'
		pattern:       r'/([^/?#]+)/res/(\d+)'
		example:       'https://8kun.top/a/res/12345.html'
		new:           fn () Site {
			return &VichanThread{}
		}
	},
	Class{
		...site
		name:        'VichanBoardExtractor'
		subcategory: 'board'
		pattern:     r'/([^/?#]+)(?:/index|/catalog|/\d+|/?$)'
		example:     'https://8kun.top/a/'
		new:         fn () Site {
			return &VichanBoard{}
		}
	},
]

struct VichanThread {
	extractor.Extractor
}

fn (mut x VichanThread) items() ! {
	board, thread_ := x.group(-2), x.group(-1)
	posts := x.request_json('${x.root}/${board}/res/${thread_}.json')!.at('posts')!

	op := posts.idx(0)!
	mut title := op.get('sub')
	if !title.truthy() {
		title = v(text.remove_html(op.at('com')!.or_(v('')).str()))
	}
	data := value.dict({
		'board':  v(board)
		'thread': v(thread_)
		'title':  v(value.slice(text.unescape(title.str()), 0, 50))
		'num':    v(0)
	})

	x.yield_directory(data)!
	for post in posts.iter()! {
		if post.has('filename') {
			x.process(post, data)!
			if post.has('extra_files') {
				for i, filedata in post.at('extra_files')!.iter()! {
					post.set('num', i + 1)
					x.process(post, filedata)!
				}
			}
		}
	}
}

fn (mut x VichanThread) process(post Value, data Value) ! {
	post.update(data)
	ext := post.at('ext')!.str()
	tim := post.at('tim')!
	url := if x.category != '8kun' {
		'${x.root}/${post.at('board')!}/src/${tim}${ext}'
	} else {
		if !tim.is_str() {
			return value.new_error('TypeError', "object of type '${tim.type_name()}' has no len()")
		}
		if tim.len() > 16 {
			'https://media.128ducks.com/file_store/${tim}${ext}'
		} else {
			'https://media.128ducks.com/${post.at('board')!}/src/${tim}${ext}'
		}
	}
	post.set('extension', value.slice(ext, 1))
	post.set('url', url)
	x.yield_url(url, post)!
}

struct VichanBoard {
	extractor.Extractor
}

fn (mut x VichanBoard) items() ! {
	board := x.group(-1)
	threads := x.request_json('${x.root}/${board}/threads.json')!

	for page in threads.iter()! {
		for thread_ in page.at('threads')!.iter()! {
			url := '${x.root}/${board}/res/${thread_.at('no')!}.html'
			thread_.set('page', page.at('page')!)
			thread_.set('_extractor', 'VichanThreadExtractor')
			x.yield_queue(url, thread_)!
		}
	}
}
