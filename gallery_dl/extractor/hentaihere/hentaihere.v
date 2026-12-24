// Copyright 2016-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hentaihere.com/
module hentaihere

import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category: 'hentaihere'
	root:     'https://hentaihere.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:        'HentaihereChapterExtractor'
		category:    'hentaihere'
		archive_fmt: '{chapter_id}_{page}'
		root:        'https://hentaihere.com'
		pattern:     r'(?:https?://)?(?:www\.)?hentaihere\.com(/reader/\d+(?:-[^/?#]*)?/\d+|/m/S\d+/[^/?#]+())'
		example:     'https://hentaihere.com/reader/12345-TITLE/12345'
		new:         fn () Site {
			return &HentaihereChapter{}
		}
	},
	Class{
		...site
		name:             'HentaihereMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'HentaihereChapterExtractor'
		pattern:          r'(?:https?://)?(?:www\.)?hentaihere\.com(/(?:original|doujinshi)/(\d+)(?:-[^/?#]*)?|/m/S(\d+))'
		example:          'https://hentaihere.com/original/12345-TITLE'
		new:              fn () Site {
			return &HentaihereManga{}
		}
	},
]

struct HentaihereChapter {
	extractor.GalleryExtractor
mut:
	manga_id string
	chapter  string
}

fn (mut x HentaihereChapter) setup() ! {
	x.manga_id, x.chapter = x.group(0), x.group(1)
	x.page_url = '${x.root}/m/S${x.manga_id}/${x.chapter}/1'
}

fn (mut x HentaihereChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x HentaihereChapter) metadata(page string) !Value {
	title := text.extr(page, '<title>', '</title>')
	chapter_id := text.extr(page, 'report/C', '"')
	chapter, sep, minor := text.partition(x.chapter, '.')
	m := re.re(r'Page 1 \| (.+) \(([^)]+)\) - Chapter \d+: (.+) by (.+) at ').match_(title) or {
		return value.new_error('TypeError', "'NoneType' object is not subscriptable")
	}
	return value.dict({
		'manga':         v(m.group(1))
		'manga_id':      v(text.parse_int(x.manga_id))
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(sep + minor)
		'chapter_id':    v(text.parse_int(chapter_id))
		'type':          v(m.group(2))
		'title':         v(m.group(3))
		'author':        v(m.group(4))
		'lang':          v('en')
		'language':      v('English')
	})
}

fn (mut x HentaihereChapter) images(page string, emit Emit) ! {
	images := text.extr(page, 'var rff_imageList = ', ';')
	for part in util.json_loads(images)!.iter()! {
		emit(extractor.image('https://hentaicdn.com/hentai' + part.to_str()!))!
	}
}

struct HentaihereManga {
	extractor.MangaExtractor
}

fn (mut x HentaihereManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x HentaihereManga) chapters(page string) ![]Value {
	mut results := []Value{}

	start := (page.index('itemscope itemtype="http://schema.org/Book') or { -1 }) + 1
	manga, manga_end := text.extract(page, '<span itemprop="name">', '</span>', start)
	mtype, mtype_end := text.extract(page, '<span class="mngType text-danger">[', ']</span>',
		manga_end)
	manga_id := text.parse_int(x.page_url.trim_right('/').all_after_last('/')[1..])

	mut pos := mtype_end
	for {
		_, marker_end := text.extract(page, '<li class="sub-chp clearfix">', '', pos)
		if marker_end == pos {
			return results
		}
		mut url, mut chapter_id := '', ''
		url, pos = text.extract(page, '<a href="', '"', marker_end)

		name, end := text.extract(page, 'title="Tagged: -">\n', '<', pos)
		if end == pos {
			return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
		}
		chapter_id, pos = text.extract(page, '/C', '"', end)
		number, _, title := text.partition(text.strip(text.unescape(name)), ' - ')
		chapter, sep, minor := text.partition(number, '.')

		results << extractor.chapter(url, value.dict({
			'manga_id':      v(manga_id)
			'manga':         if manga_end == start { value.none_ } else { v(manga) }
			'chapter':       v(text.parse_int(chapter))
			'chapter_minor': v(sep + minor)
			'chapter_id':    v(text.parse_int(chapter_id))
			'type':          if mtype_end == manga_end { value.none_ } else { v(mtype) }
			'title':         v(title)
			'lang':          v('en')
			'language':      v('English')
		}))
	}
	return results
}
