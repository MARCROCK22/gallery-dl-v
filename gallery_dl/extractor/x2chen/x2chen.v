// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for 2chen boards
module x2chen

import gallery_dl.dt
import gallery_dl.expr
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.value { Value, new_dict, v }

const family = extractor.new_family('2chen', [
	Instance{
		category: 'sturdychan'
		root:     'https://sturdychan.help'
		pattern:  r'(?:sturdychan\.help|2chen\.(?:moe|club))'
	},
	Instance{
		category: 'schan'
		root:     'https://schan.help'
		pattern:  r'schan\.help'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: '2chen'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          '_2chenThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} {title}']
		filename_fmt:  '{time} {filename}.{extension}'
		archive_fmt:   '{board}_{thread}_{no}_{time}'
		pattern:       r'/([^/?#]+)/(\d+)'
		example:       'https://sturdychan.help/a/12345/'
		new:           fn () Site {
			return &X2chenThread{}
		}
	},
	Class{
		...site
		name:        '_2chenBoardExtractor'
		subcategory: 'board'
		pattern:     '/([^/?#]+)(?:/catalog|/?\$)'
		example:     'https://sturdychan.help/a/'
		new:         fn () Site {
			return &X2chenBoard{}
		}
	},
]

struct X2chenThread {
	extractor.Extractor
}

fn (mut x X2chenThread) items() ! {
	board, thread_ := x.group(-2), x.group(-1)
	x.kwdict.set('thread', thread_)
	url := '${x.root}/${board}/${thread_}'
	page := x.request(url, encoding: 'utf-8', notfound: x.cls.subcategory)!.text()

	_, pos := text.extract_all(page, [['board', 'class="board">/', '/<']], values: x.kwdict)
	title, end := text.extract(page, '<h3>', '</h3>', pos)
	if end == pos {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}
	x.kwdict.set('title', text.unescape(title))

	x.yield_directory(new_dict())!
	for html in text.extract_iter(page, 'class="glass media', '</article>') {
		post := parse(html)
		mut post_url := post.get('url').str()
		if post_url == '' {
			continue
		}
		if post_url[0] == `/` {
			post_url = x.root + post_url
		}
		post_url = post_url.all_before('?')
		post.set('url', post_url)

		date := post.get('date').datetime()
		if date.invalid {
			return value.new_error('ValueError', 'year 0 is out of range')
		}
		// upstream takes the date for one in local time
		post.set('time', expr.local_to_utc(date.timestamp()))
		x.yield_url(post_url, text.nameext_from_url(post.get('filename').str(), post))!
	}
}

fn parse(post string) Value {
	mut extr := text.extract_from(post)
	name := text.unescape(extr.get('<span>', '</span>'))
	_, _, date := text.partition(extr.get('<time', '<'), '>')
	no := extr.get('href="#p', '"')
	filename := text.unescape(extr.get('download="', '"'))
	url := text.extr(extr.get('<figure>', '</'), 'href="', '"')
	return value.dict({
		'name':     v(name)
		'date':     v(dt.parse(date, '%d %b %Y (%a) %H:%M:%S'))
		'no':       v(no)
		'filename': v(filename)
		'url':      v(url)
		'hash':     v(extr.get('data-hash="', '"'))
	})
}

struct X2chenBoard {
	extractor.Extractor
}

fn (mut x X2chenBoard) items() ! {
	url := '${x.root}/${x.group(-1)}/catalog'
	page := x.request(url, notfound: x.cls.subcategory)!.text()
	data := value.dict({
		'_extractor': v('_2chenThreadExtractor')
	})
	for thread_ in text.extract_iter(page, '<figure><a href="', '"') {
		x.yield_queue(x.root + thread_, data)!
	}
}
