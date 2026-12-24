// Copyright 2017-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.2chan.net/
module x2chan

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

pub const classes = [
	Class{
		name:          '_2chanThreadExtractor'
		category:      '2chan'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board_name}', '{thread}']
		filename_fmt:  '{tim}.{extension}'
		archive_fmt:   '{board}_{thread}_{tim}'
		pattern:       r'(?:https?://)?([\w-]+)\.2chan\.net/([^/?#]+)/res/(\d+)'
		example:       'https://dec.2chan.net/12/res/12345.htm'
		new:           fn () Site {
			return &X2chanThread{}
		}
	},
]

struct X2chanThread {
	extractor.Extractor
mut:
	server    string
	board     string
	thread_id string
}

fn (mut x X2chanThread) setup() ! {
	x.server, x.board, x.thread_id = x.group(0), x.group(1), x.group(2)
}

fn (mut x X2chanThread) items() ! {
	page := x.request('https://${x.server}.2chan.net/${x.board}/res/${x.thread_id}.htm')!.text()
	data := x.metadata(page)
	x.yield_directory(data)!
	for post in posts(page)! {
		if !post.has('filename') {
			continue
		}
		post.update(data)
		url := 'https://${x.server}.2chan.net/${x.board}/src/${post.get('filename')}'
		x.yield_url(url, post)!
	}
}

// metadata collects metadata for the job.
fn (x &X2chanThread) metadata(page string) Value {
	title, _, boardname := text.rpartition(text.extr(page, '<title>', '</title>'), ' - ')
	return value.dict({
		'server':     v(x.server)
		'title':      v(title)
		'board':      v(x.board)
		'board_name': v(value.slice(boardname, 0, -4))
		'thread':     v(x.thread_id)
	})
}

// posts builds a list of all post objects.
fn posts(page string) ![]Value {
	thread_ := text.extr(page, '<div class="thre"', '<div style="clear:left"></div>')
	mut res := []Value{}
	for post in thread_.split('<table border=0>') {
		res << parse(post)!
	}
	return res
}

// parse builds a post object by extracting data from an HTML post.
fn parse(post string) !Value {
	data := extract_post(post)
	if data.get('name').truthy() {
		data.set('name', text.strip(data.get('name').str()))
	}
	path := text.extr(post, '<a href="/', '"')
	if path != '' && !path.starts_with('bin/jump') {
		extract_image(post, data)
		tim, _, extension := text.partition(data.get('filename').as_str('partition')!, '.')
		data.set('tim', tim)
		data.set('extension', extension)
		data.set('time', value.slice(tim, 0, -3))
		data.set('ext', '.' + extension)
	}
	return data
}

fn extract_post(post string) Value {
	data, _ := text.extract_all(post, [
		['post', 'class="csb">', '<'],
		['name', 'class="cnm">', '<'],
		['now', 'class="cnw">', '<'],
		['no', 'class="cno">No.', '<'],
		['', '<blockquote', ''],
		['com', '>', '</blockquote>'],
	])
	return data
}

fn extract_image(post string, data Value) {
	text.extract_all(post, [
		['', '_blank', ''],
		['filename', '>', '<'],
		['fsize', '(', ' '],
	], values: data)
}
