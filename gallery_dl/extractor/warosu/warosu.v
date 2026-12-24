// Copyright 2017-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://warosu.org/
module warosu

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { DateTime, Value, v }

pub const classes = [
	Class{
		name:          'WarosuThreadExtractor'
		category:      'warosu'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} - {title}']
		filename_fmt:  '{tim} {filename}.{extension}'
		archive_fmt:   '{board}_{thread}_{tim}'
		root:          'https://warosu.org'
		pattern:       r'(?:https?://)?(?:www\.)?warosu\.org/([^/]+)/thread/(\d+)'
		example:       'https://warosu.org/a/thread/12345'
		new:           fn () Site {
			return &WarosuThread{}
		}
	},
]

struct WarosuThread {
	extractor.Extractor
mut:
	board     string
	thread_id string
}

fn (mut x WarosuThread) setup() ! {
	x.board, x.thread_id = x.group(0), x.group(1)
}

fn (mut x WarosuThread) items() ! {
	page := x.request('${x.root}/${x.board}/thread/${x.thread_id}')!.text()
	data := x.metadata(page)!
	posts := x.posts(page)!

	if !data.get('title').truthy() {
		title := text.unescape(text.remove_html(posts[0].get('com').str()))
		data.set('title', value.slice(title, 0, 50))
	}

	x.yield_directory(data)!
	for post in posts {
		if post.has('image') {
			for key in ['w', 'h', 'no', 'time', 'tim'] {
				post.set(key, text.parse_int(post.at(key)!))
			}
			date := DateTime{
				...dt.parse_ts(post.get('time'))
				invalid: false // strftime() of upstream's NullDatetime is that of 0001-01-01
			}
			// avoid zero-padding 'day' with %d
			post.set('now', date.strftime('%a, %b ${date.day}, %Y %H:%M:%S'))
			post.update(data)
			x.yield_url(post.get('image').str(), post)!
		}
	}
}

fn (x &WarosuThread) metadata(page string) !Value {
	return value.dict({
		'board':      v(x.board)
		'thread':     v(x.thread_id)
		'board_name': v(text.strip(text.extr(page, '<title>', '</title>').split(' - ')[1] or {
			return value.new_error('IndexError', 'list index out of range')
		}))
		'title':      v(text.unescape(text.extr(page, 'property="og:title" content="', '"')))
	})
}

// posts builds a list of all post objects.
fn (x &WarosuThread) posts(page string) ![]Value {
	content := text.extr(page, '<div class="content"', '</form>')
	needle := '<table>'
	mut posts := []Value{}
	for post in content.split(needle) {
		posts << x.parse(post)!
	}
	return posts
}

// parse builds a post object by extracting data from an HTML post.
fn (x &WarosuThread) parse(post string) !Value {
	data := extract_post(post)
	if post.contains('<span class="fileinfo') && x.extract_image(post, data)! {
		_, _, part := text.rpartition(data.get('image').str(), '/')
		tim, _, extension := text.partition(part, '.')
		data.set('tim', tim)
		data.set('extension', extension)
		data.set('ext', '.' + extension)
	}
	return data
}

fn extract_post(post string) Value {
	mut extr := text.extract_from(post)
	no := extr.get('id="p', '"')
	name := text.strip(extr.get('class="postername ">', '<'))
	time := extr.get('class="posttime" title="', '000"')
	com := text.strip(extr.get('<blockquote>', '</blockquote>'))
	return value.dict({
		'no':   v(no)
		'name': v(name)
		'time': v(time)
		'com':  v(text.unescape(text.remove_html(com)))
	})
}

fn (x &WarosuThread) extract_image(post string, data Value) !bool {
	mut extr := text.extract_from(post)
	extr.get('<span class="fileinfo', '')
	data.set('fsize', extr.get('File: ', ', '))
	data.set('w', extr.get('', 'x'))
	data.set('h', extr.get('', ', '))
	filename, _, _ := text.rpartition(text.rstrip(extr.get('', '<')), '.')
	data.set('filename', text.unquote(filename))
	extr.get('<br', '')

	mut url := extr.get('<a href=', '>')
	if url != '' {
		url = url.trim('"\'')
		if url == '' {
			return value.new_error('IndexError', 'string index out of range')
		}
		if url[0] == `/` {
			data.set('image', x.root + url)
		} else if !url.contains('warosu.') {
			return false
		} else {
			data.set('image', url)
		}
		return true
	}
	return false
}
