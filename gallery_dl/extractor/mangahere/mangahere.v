// Copyright 2015-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.mangahere.cc/
module mangahere

import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const root_mobile = 'https://m.mangahere.cc'

// site is what the classes have in common.
const site = Class{
	category: 'mangahere'
	root:     'https://www.mangahere.cc'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangahereChapterExtractor'
		category: 'mangahere'
		root:     'https://www.mangahere.cc'
		pattern:  r'(?:https?://)?(?:www\.|m\.)?mangahere\.c[co]/manga/([^/]+(?:/v0*(\d+))?/c([^/?#]+))'
		example:  'https://www.mangahere.cc/manga/TITLE/c001/1.html'
		new:      fn () Site {
			return &MangahereChapter{}
		}
	},
	Class{
		...site
		name:             'MangahereMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangahereChapterExtractor'
		pattern:          r'(?:https?://)?(?:www\.|m\.)?mangahere\.c[co](/manga/[^/?#]+/?)(?:#.*)?$'
		example:          'https://www.mangahere.cc/manga/TITLE'
		new:              fn () Site {
			return &MangahereManga{}
		}
	},
]

// back is the position `n` characters before `pos`. As in Python, one before the start of the text
// counts from its end.
fn back(s string, pos int, n int) int {
	start := pos - value.slice(s[..pos], -n).len
	left := n - s[start..pos].len_utf8()
	return if left > 0 { s.len - value.slice(s, -left).len } else { start }
}

// extract_text is text.unescape(text.extract(...)[0]): a TypeError when there is no such text.
fn extract_text(page string, begin string, end string, pos int) !(string, int) {
	txt, next := text.extract(page, begin, end, pos)
	if next == pos {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}
	return text.unescape(txt), next
}

struct MangahereChapter {
	extractor.GalleryExtractor
mut:
	part    string
	volume  string
	chapter string
	base_   string
}

fn (mut x MangahereChapter) setup() ! {
	x.part, x.volume, x.chapter = x.group(0), x.group(1), x.group(2)
	x.base_ = '${root_mobile}/manga/${x.part}/'
	x.page_url = x.base_ + '1.html'
	x.images_lazy = true
}

fn (mut x MangahereChapter) init() ! {
	x.session.headers.set('Referer', root_mobile + '/')
}

fn (mut x MangahereChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x MangahereChapter) metadata(page string) !Value {
	end := page.index('</select>') or {
		return value.new_error('ValueError', 'substring not found')
	}
	mut pos := back(page, end, 40)
	mut count, mut manga_id, mut chapter_id := '', '', ''
	count, pos = text.extract(page, '>', '<', pos)
	manga_id, pos = text.extract(page, 'series_id = ', ';', pos)
	chapter_id, pos = text.extract(page, 'chapter_id = ', ';', pos)
	manga, _ := extract_text(page, '"name":"', '"', pos)!
	chapter, dot, minor := text.partition(x.chapter, '.')

	return value.dict({
		'manga':         v(manga)
		'manga_id':      v(text.parse_int(manga_id))
		'title':         x.get_title()!
		'volume':        v(text.parse_int(x.volume))
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(dot + minor)
		'chapter_id':    v(text.parse_int(chapter_id))
		'count':         v(text.parse_int(count))
		'lang':          v('en')
		'language':      v('English')
	})
}

fn (mut x MangahereChapter) images(first string, emit Emit) ! {
	mut page := first
	mut pnum := 1

	for {
		first_url, pos := extract_text(page, '<img src="', '"', 0)!
		emit(extractor.image(text.ensure_http_scheme(first_url)))!
		second_url, _ := extract_text(page, ' src="', '"', pos)!
		emit(extractor.image(text.ensure_http_scheme(second_url)))!
		pnum += 2
		page = x.request('${x.base_}${pnum}.html')!.text()
	}
}

fn (mut x MangahereChapter) get_title() !Value {
	url := '${x.root}/manga/${x.part}/'
	page := x.request(url)!.text()

	mut pos := (page.index(x.part) or { return v('') }) + x.part.len
	pos = (text.index(page, x.part, pos) or { return v('') }) + x.part.len
	return text.extract_value(page[pos..], ' title="', '"')
}

struct MangahereManga {
	extractor.MangaExtractor
}

fn (mut x MangahereManga) init() ! {
	x.cookies.set('isAdult', '1', 'www.mangahere.cc')
}

fn (mut x MangahereManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x MangahereManga) chapters(first string) ![]Value {
	mut results := []Value{}
	manga, mut pos := extract_text(first, '<meta name="og:title" content="', '"', 0)!

	page, _ := text.extract(first, 'id="chapterlist"', 'class="detail-main-list-more"', pos)
	pos = 0
	for {
		mut url := ''
		url, pos = text.extract(page, ' href="', '"', pos)
		if url == '' {
			return results
		}
		info, info_end := text.extract(page, 'class="title3">', '<', pos)
		if info_end == pos {
			return value.new_error('TypeError',
				"expected string or bytes-like object, got 'NoneType'")
		}
		date, date_end := text.extract(page, 'class="title2">', '<', info_end)
		pos = date_end

		mut volume, mut chapter, mut minor, mut title := '', '', '', ''
		if m := re.re(r'(?:Vol\.0*(\d+) )?Ch\.0*(\d+)(\S*)(?: - (.*))?').match_(info) {
			volume, chapter, minor, title = m.group(1), m.group(2), m.group(3), m.group(4)
		} else {
			_, _, name := text.rpartition(value.slice(url, 0, -1), '/c')
			chapter, _, minor = text.partition(name, '.')
			minor = '.' + minor
		}

		results << extractor.chapter(text.urljoin(x.root, url), value.dict({
			'manga':         v(manga)
			'title':         v(text.unescape(title))
			'volume':        v(text.parse_int(volume))
			'chapter':       v(text.parse_int(chapter))
			'chapter_minor': v(minor)
			'date':          if date_end == info_end { value.none_ } else { v(date) }
			'lang':          v('en')
			'language':      v('English')
		}))
	}
	return results
}
