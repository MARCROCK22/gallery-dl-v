// Copyright 2023-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://4chanarchives.com/
module x4chanarchives

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

// site is what the classes have in common.
const site = Class{
	category: '4chanarchives'
	root:     'https://4chanarchives.com'
}

pub const classes = [
	Class{
		...site
		name:          '_4chanarchivesThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} - {title}']
		filename_fmt:  '{no}-{filename}.{extension}'
		archive_fmt:   '{board}_{thread}_{no}'
		referer:       false
		pattern:       r'(?:https?://)?4chanarchives\.com/board/([^/?#]+)/thread/(\d+)'
		example:       'https://4chanarchives.com/board/a/thread/12345/'
		new:           fn () Site {
			return &X4chanarchivesThread{}
		}
	},
	Class{
		...site
		name:        '_4chanarchivesBoardExtractor'
		subcategory: 'board'
		pattern:     r'(?:https?://)?4chanarchives\.com/board/([^/?#]+)(?:/(\d+))?/?$'
		example:     'https://4chanarchives.com/board/a/'
		new:         fn () Site {
			return &X4chanarchivesBoard{}
		}
	},
]

struct X4chanarchivesThread {
	extractor.Extractor
mut:
	board     string
	thread_id string
}

fn (mut x X4chanarchivesThread) setup() ! {
	x.board, x.thread_id = x.group(0), x.group(1)
}

fn (mut x X4chanarchivesThread) items() ! {
	page := x.request('${x.root}/board/${x.board}/thread/${x.thread_id}')!.text()
	data := x.metadata(page)
	list := posts(page)

	if !data.get('title').truthy() {
		if list.len == 0 {
			return value.new_error('IndexError', 'list index out of range')
		}
		title := text.unescape(text.remove_html(list[0].get('com').str()))
		data.set('title', value.slice(title, 0, 50))
	}

	for post in list {
		post.update(data)
		x.yield_directory(post)!
		if post.has('url') {
			x.yield_url(post.get('url').str(), post)!
		}
	}
}

fn (x &X4chanarchivesThread) metadata(page string) Value {
	return value.dict({
		'board':  v(x.board)
		'thread': v(x.thread_id)
		'title':  v(text.unescape(text.extr(page, 'property="og:title" content="', '"')))
	})
}

// posts builds a list of all post objects.
fn posts(page string) []Value {
	return text.extract_iter(page, 'id="pc', '</blockquote>').map(parse(it))
}

// parse builds a post object by extracting data from an HTML post.
fn parse(html string) Value {
	post := extract_post(html)
	if pos := html.index('>File: <') {
		extract_file(html, pos, post)
		_, _, extension := text.rpartition(post.get('url').str(), '.')
		post.set('extension', extension)
	}
	return post
}

fn extract_post(html string) Value {
	mut extr := text.extract_from(html)
	no := text.parse_int(extr.get('', '"'))
	name := extr.get('class="name">', '<')
	time := text.rstrip(extr.get('class="dateTime postNum" >', '<'))
	// without a comment, upstream's html.find() is -1
	quote := if pos := html.index('<blockquote') { html[pos..] } else { value.slice(html, -1) }
	_, _, com := text.partition(quote, '>')
	return value.dict({
		'no':   v(no)
		'name': v(name)
		'time': v(time)
		'com':  v(text.unescape(com))
	})
}

fn extract_file(html string, pos int, post Value) {
	mut extr := text.extract_from(html, pos: pos)
	post.set('url', extr.get('href="', '"'))
	filename, _, _ := text.rpartition(extr.get('>', '<'), '.')
	post.set('filename', text.unquote(filename))
	post.set('fsize', extr.get('(', ', '))
	post.set('w', text.parse_int(extr.get('', 'x')))
	post.set('h', text.parse_int(extr.get('', ')')))
}

struct X4chanarchivesBoard {
	extractor.Extractor
mut:
	board string
	page  string
}

fn (mut x X4chanarchivesBoard) setup() ! {
	x.board, x.page = x.group(0), x.group(1)
}

fn (mut x X4chanarchivesBoard) items() ! {
	data := value.dict({
		'_extractor': v('_4chanarchivesThreadExtractor')
	})
	mut pnum := text.parse_int(x.page, 1)
	needle := '<span class="postNum desktop">
                        <span><a href="'

	for {
		page := x.request('${x.root}/board/${x.board}/${pnum}')!.text()

		threads := text.extract_iter(page, needle, '"')
		for thread_ in threads {
			x.yield_queue(thread_, data)!
		}

		if threads.len == 0 {
			return
		}
		pnum++
	}
}
