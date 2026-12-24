// Copyright 2017-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fanfox.net/
module mangafox

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.|m\.)?(?:fanfox\.net|mangafox\.me)'

// site is what the classes have in common.
const site = Class{
	category: 'mangafox'
	root:     'https://m.fanfox.net'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangafoxChapterExtractor'
		category: 'mangafox'
		root:     'https://m.fanfox.net'
		pattern:  base_pattern + r'(/manga/[^/?#]+/((?:v([^/?#]+)/)?c(\d+)([^/?#]*)))'
		example:  'https://fanfox.net/manga/TITLE/v01/c001/1.html'
		new:      fn () Site {
			return &MangafoxChapter{}
		}
	},
	Class{
		...site
		name:             'MangafoxMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangafoxChapterExtractor'
		pattern:          base_pattern + '(/manga/[^/?#]+)/?\$'
		example:          'https://fanfox.net/manga/TITLE'
		new:              fn () Site {
			return &MangafoxManga{}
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

struct MangafoxChapter {
	extractor.GalleryExtractor
mut:
	cstr    string
	volume  string
	chapter string
	minor   string
	urlbase string
}

fn (mut x MangafoxChapter) setup() ! {
	x.cstr, x.volume, x.chapter, x.minor = x.group(1), x.group(2), x.group(3), x.group(4)
	x.urlbase = x.root + x.group(0)
	x.page_url = x.urlbase + '/1.html'
	x.images_lazy = true
}

fn (mut x MangafoxChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x MangafoxChapter) metadata(page string) !Value {
	manga, mut pos := extract_text(page, '<title>', '</title>', 0)!
	pos = if end := text.index(page, '</select>', pos) {
		back(page, end, 40)
	} else {
		// upstream's find() gives -1
		back(page, 0, 41)
	}
	mut count, mut sid, mut cid := '', '', ''
	count, pos = text.extract(page, '>', '<', pos)
	sid, pos = text.extract(page, 'var series_id =', ';', pos)
	cid, pos = text.extract(page, 'var chapter_id =', ';', pos)

	return value.dict({
		'manga':          v(manga)
		'volume':         v(text.parse_int(x.volume))
		'chapter':        v(text.parse_int(x.chapter))
		'chapter_minor':  v(x.minor)
		'chapter_string': v(x.cstr)
		'count':          v(text.parse_int(count))
		'sid':            v(text.parse_int(sid))
		'cid':            v(text.parse_int(cid))
	})
}

fn (mut x MangafoxChapter) images(first string, emit Emit) ! {
	mut page := first
	mut pnum := 1
	for {
		first_url, pos := extract_text(page, '<img src="', '"', 0)!
		emit(extractor.image(text.ensure_http_scheme(first_url)))!
		second_url, _ := extract_text(page, ' src="', '"', pos)!
		emit(extractor.image(text.ensure_http_scheme(second_url)))!

		pnum += 2
		page = x.request('${x.urlbase}/${pnum}.html')!.text()
	}
}

struct MangafoxManga {
	extractor.MangaExtractor
}

fn (mut x MangafoxManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x MangafoxManga) chapters(page string) ![]Value {
	mut results := []Value{}

	mut extr := text.extract_from(page)
	manga := extr.get('<p class="title">', '</p>')
	author := extr.get('<p>Author(s):', '</p>')
	extr.get('<dd class="chlist">', '')

	genres, _, summary := text.partition(text.extr(page, '<div class="manga-genres">', '</section>'),
		'<div class="manga-summary">')

	data := value.dict({
		'manga':       v(text.unescape(manga))
		'author':      v(text.remove_html(author))
		'description': v(text.unescape(text.remove_html(summary)))
		'tags':        v(text.split_html(genres))
		'lang':        v('en')
		'language':    v('English')
	})

	for {
		url := 'https://' + extr.get('<a href="//', '"')
		m := classes[0].match_(url) or { return results }

		chapter := value.dict({
			'volume':         v(text.parse_int(m.group(3)))
			'chapter':        v(text.parse_int(m.group(4)))
			'chapter_minor':  v(m.group(5))
			'chapter_string': v(m.group(2))
			'date':           v(dt.parse(extr.get('right">', '</span>'), '%b %d, %Y'))
		})
		chapter.update(data)
		results << extractor.chapter(url, chapter)
	}
	return results
}
