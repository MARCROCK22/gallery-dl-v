// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for http://www.keenspot.com/
module keenspot

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { v }

pub const classes = [
	Class{
		name:          'KeenspotComicExtractor'
		category:      'keenspot'
		subcategory:   'comic'
		directory_fmt: ['{category}', '{comic}']
		archive_fmt:   '{comic}_{filename}'
		pattern:       r'(?:https?://)?(?!www\.|forums\.)([\w-]+)\.keenspot\.com(/.+)?'
		example:       'http://COMIC.keenspot.com/'
		new:           fn () Site {
			return &KeenspotComic{}
		}
	},
]

// Next is the way to find the URL of the next page.
enum Next {
	needle
	link
	id
	lastblood
	brawl
}

struct KeenspotComic {
	extractor.Extractor
mut:
	comic  string
	path   string
	needle string
	image  string = 'class="ksc"'
	next   Next
}

fn (mut x KeenspotComic) setup() ! {
	x.comic = text.lower(x.group(0))
	x.path = x.group(1)
	x.root = 'http://' + x.comic + '.keenspot.com'
}

fn (mut x KeenspotComic) items() ! {
	data := v({
		'comic': x.comic
	})
	x.yield_directory(data)!

	response := x.request(x.root + '/')!
	if response.history.len > 0 {
		x.root = text.root_from_url(response.request.url)
	}
	mut page := response.text()

	mut url := x.first(page)
	if x.path != '' {
		url = x.root + x.path
	}

	mut prev := ''
	ilen := x.image.len
	for url != '' && url != prev {
		prev = url
		page = x.request(text.urljoin(x.root, url))!.text()

		mut pos := 0
		for {
			pos = text.index(page, x.image, pos) or { break }
			start := pos + ilen
			mut img, end := text.extract(page, 'src="', '"', start)
			if end == start {
				return value.new_error('AttributeError', "'NoneType' object has no attribute 'endswith'")
			}
			pos = end
			if img.ends_with('.js') {
				continue
			}
			if img == '' {
				return value.new_error('IndexError', 'string index out of range')
			}
			if img[0] == `/` {
				img = x.root + img
			} else if img.contains('youtube.com/') {
				img = 'ytdl:' + img
			}
			x.yield_url(img, text.nameext_from_url(img, data))!
		}

		url = x.next_page(page)!
	}
}

fn (mut x KeenspotComic) first(page string) string {
	if x.comic == 'brawlinthefamily' {
		x.next = .brawl
		x.image = '<div id="comic">'
		return 'http://brawlinthefamily.keenspot.com/comic/theshowdown/'
	}

	url := text.extr(page, '<link rel="first" href="', '"')
	if url != '' {
		if x.comic == 'porcelain' {
			x.needle = 'id="porArchivetop_"'
		} else {
			x.next = .link
		}
		return url
	}

	if pos := page.index('id="first_day1"') {
		x.next = .id
		return text.rextr(page, 'href="', '"', pos: pos)
	}

	if pos := page.index('>FIRST PAGE<') {
		if x.comic == 'lastblood' {
			x.next = .lastblood
			x.image = '<div id="comic">'
		} else {
			x.next = .id
		}
		return text.rextr(page, 'href="', '"', pos: pos)
	}

	if pos := page.index('<div id="kscomicpart"') {
		x.needle = '<a href="/archive.html'
		href, _ := text.extract(page, 'href="', '"', pos)
		return href
	}

	if pos := page.index('>First Comic<') { // twokinds
		x.image = '</header>'
		x.needle = 'class="navarchive"'
		return text.rextr(page, 'href="', '"', pos: pos)
	}

	if pos := page.index('id="flip_FirstDay"') { // flipside
		x.image = 'class="flip_Pages ksc"'
		x.needle = 'id="flip_ArcButton"'
		return text.rextr(page, 'href="', '"', pos: pos)
	}

	x.log.error('Unrecognized page layout')
	return ''
}

fn (x &KeenspotComic) next_page(page string) !string {
	match x.next {
		.needle {
			url, _ := text.extract(page, 'href="', '"', find(page, x.needle)! + x.needle.len)
			return url
		}
		.link {
			return text.extr(page, '<link rel="next" href="', '"')
		}
		.id {
			pos := page.index('id="next_') or { return '' }
			return text.rextr(page, 'href="', '"', pos: pos)
		}
		.lastblood {
			url, _ := text.extract(page, "href='", "'", find(page, "link rel='next'")!)
			return url
		}
		.brawl {
			url := text.rextr(page, 'href="', '"', pos: find(page, 'comic-nav-next')!)
			return if url.contains('?random') { '' } else { url }
		}
	}
}

// find is Python's page.index(sub).
fn find(page string, sub string) !int {
	return page.index(sub) or { return value.new_error('ValueError', 'substring not found') }
}
