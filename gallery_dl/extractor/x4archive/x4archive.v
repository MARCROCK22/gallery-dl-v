// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://4archive.org/
module x4archive

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

// site is what the classes have in common.
const site = Class{
	category: '4archive'
	root:     'https://4archive.org'
}

pub const classes = [
	Class{
		...site
		name:          '_4archiveThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} {title}']
		filename_fmt:  '{no} {filename}.{extension}'
		archive_fmt:   '{board}_{thread}_{no}'
		referer:       false
		pattern:       r'(?:https?://)?4archive\.org/board/([^/?#]+)/thread/(\d+)'
		example:       'https://4archive.org/board/a/thread/12345/'
		new:           fn () Site {
			return &X4archiveThread{}
		}
	},
	Class{
		...site
		name:        '_4archiveBoardExtractor'
		subcategory: 'board'
		pattern:     r'(?:https?://)?4archive\.org/board/([^/?#]+)(?:/(\d+))?/?$'
		example:     'https://4archive.org/board/a/'
		new:         fn () Site {
			return &X4archiveBoard{}
		}
	},
]

struct X4archiveThread {
	extractor.Extractor
mut:
	board     string
	thread_id string
}

fn (mut x X4archiveThread) setup() ! {
	x.board, x.thread_id = x.group(0), x.group(1)
}

fn (mut x X4archiveThread) items() ! {
	page := x.request('${x.root}/board/${x.board}/thread/${x.thread_id}')!.text()
	data := x.metadata(page)
	posts := page.split('class="postContainer')[1..].map(parse(it))

	if !data.get('title').truthy() {
		if posts.len == 0 {
			return value.new_error('IndexError', 'list index out of range')
		}
		data.set('title', value.slice(posts[0].get('com').str(), 0, 50))
	}

	for post in posts {
		post.update(data)
		post.set('time', i64(dt.to_ts(post.get('date').datetime())))
		x.yield_directory(post)!
		if post.has('url') {
			x.yield_url(post.get('url').str(), text.nameext_from_url(post.get('filename').str(),
				post))!
		}
	}
}

fn (x &X4archiveThread) metadata(page string) Value {
	return value.dict({
		'board':  v(x.board)
		'thread': v(text.parse_int(x.thread_id))
		'title':  v(text.unescape(text.extr(page, 'class="subject">', '</span>')))
	})
}

fn parse(post string) Value {
	mut extr := text.extract_from(post)
	name := extr.get('class="name">', '</span>')
	mut date := extr.get('class="dateTime">', '<')
	if date == '' {
		date = extr.get('class="dateTime postNum" >', '<')
	}
	data := value.dict({
		'name': v(name)
		'date': v(dt.parse_iso(text.strip(date)))
		'no':   v(text.parse_int(extr.get('>Post No.', '<')))
	})
	if post.contains('class="file"') {
		extr.get('class="fileText"', '>File: <a')
		data.set('url', extr.get('href="', '"'))
		data.set('filename', extr.get('alt="Image: ', '"'))
		data.set('size', text.parse_bytes(value.slice(extr.get(' (', ', '), 0, -1)))
		data.set('width', text.parse_int(extr.get('', 'x')))
		data.set('height', text.parse_int(extr.get('', 'px')))
	}
	extr.get('<blockquote ', '')
	data.set('com', text.unescape(text.remove_html(extr.get('>', '</blockquote>'))))
	return data
}

struct X4archiveBoard {
	extractor.Extractor
mut:
	board string
	num   i64
}

fn (mut x X4archiveBoard) setup() ! {
	x.board = x.group(0)
	x.num = text.parse_int(x.group(1), 1)
}

fn (mut x X4archiveBoard) items() ! {
	data := value.dict({
		'_extractor': v('_4archiveThreadExtractor')
	})
	for {
		page := x.request('${x.root}/board/${x.board}/${x.num}')!.text()
		if !page.contains('class="thread"') {
			return
		}
		for thread_ in text.extract_iter(page, 'class="thread" id="t', '"') {
			x.yield_queue('${x.root}/board/${x.board}/thread/${thread_}', data)!
		}
		x.num++
	}
}
