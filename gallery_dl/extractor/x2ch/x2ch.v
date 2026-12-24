// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://2ch.org/
module x2ch

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { v }

const base_pattern = r'(?:https?://)?2ch\.(org|su|life|hk)'

// site is what the classes have in common.
const site = Class{
	category: '2ch'
	root:     'https://2ch.org'
}

pub const classes = [
	Class{
		...site
		name:          '_2chThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} {title}']
		filename_fmt:  '{tim}{filename:? //}.{extension}'
		archive_fmt:   '{board}_{thread}_{tim}'
		pattern:       base_pattern + r'/([^/?#]+)/res/(\d+)'
		example:       'https://2ch.org/a/res/12345.html'
		new:           fn () Site {
			return &X2chThread{}
		}
	},
	Class{
		...site
		name:        '_2chBoardExtractor'
		subcategory: 'board'
		pattern:     base_pattern + '/([^/?#]+)/?\$'
		example:     'https://2ch.org/a/'
		new:         fn () Site {
			return &X2chBoard{}
		}
	},
]

struct X2ch {
	extractor.Extractor
}

fn (mut x X2ch) setup() ! {
	tld := x.group(0)
	x.root = 'https://2ch.' + if tld == 'hk' { 'org' } else { tld }
}

struct X2chThread {
	X2ch
}

fn (mut x X2chThread) items() ! {
	board, thread_ := x.group(1), x.group(2)
	url := '${x.root}/${board}/res/${thread_}.json'
	posts := x.request_json(url)!.at('threads')!.idx(0)!.at('posts')!

	op := posts.idx(0)!
	mut title := op.get('subject')
	if !title.truthy() {
		title = v(text.remove_html(op.at('comment')!.or_(v('')).str()))
	}

	data := value.dict({
		'board':  v(board)
		'thread': v(thread_)
		'title':  v(value.slice(text.unescape(title.str()), 0, 50))
	})

	x.yield_directory(data)!
	for post in posts.iter()! {
		files := post.get('files')
		if !files.truthy() {
			continue
		}
		post.set('post_name', post.at('name')!)
		post.set('date', dt.parse_ts(post.at('timestamp')!))
		post.delete('files')
		post.delete('name')

		for file in files.iter()! {
			file.update(data)
			file.update(post)

			filename, _, _ := text.rpartition(file.at('fullname')!.as_str('rpartition')!, '.')
			file.set('filename', filename)
			tim, _, extension := text.rpartition(file.at('name')!.as_str('rpartition')!, '.')
			file.set('tim', tim)
			file.set('extension', extension)

			x.yield_url(x.root + file.at('path')!.to_str()!, file)!
		}
	}
}

struct X2chBoard {
	X2ch
}

fn (mut x X2chBoard) items() ! {
	base := '${x.root}/${x.group(1)}'

	// index page
	index := x.request_json(base + '/index.json')!
	index.set('_extractor', '_2chThreadExtractor')
	for thread_ in index.at('threads')!.iter()! {
		x.yield_queue('${base}/res/${thread_.at('thread_num')!}.html', index)!
	}

	// pages 1..n
	pages := index.at('pages')!.iter()!
	for n in pages#[1..] {
		page := x.request_json('${base}/${n}.json')!
		page.set('_extractor', '_2chThreadExtractor')
		for thread_ in page.at('threads')!.iter()! {
			x.yield_queue('${base}/res/${thread_.at('thread_num')!}.html', page)!
		}
	}
}
