// Copyright 2016-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hentai2read.com/
module hentai2read

import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category: 'hentai2read'
	root:     'https://hentai2read.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:        'Hentai2readChapterExtractor'
		category:    'hentai2read'
		archive_fmt: '{chapter_id}_{page}'
		root:        'https://hentai2read.com'
		pattern:     r'(?:https?://)?(?:www\.)?hentai2read\.com(/reader/\d+(?:-[^/?#]*)?/\d+)'
		example:     'https://hentai2read.com/reader/12345-TITLE/12345'
		new:         fn () Site {
			return &Hentai2readChapter{}
		}
	},
	Class{
		...site
		name:             'Hentai2readMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'Hentai2readChapterExtractor'
		pattern:          r'(?:https?://)?(?:www\.)?hentai2read\.com(/((?:original|doujinshi)/\d+(?:-[^/?#]*)?|[^/?#]+))'
		example:          'https://hentai2read.com/original/12345-TITLE/'
		new:              fn () Site {
			return &Hentai2readManga{}
		}
	},
]

struct Hentai2readChapter {
	extractor.GalleryExtractor
}

fn (mut x Hentai2readChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Hentai2readChapter) metadata(page string) !Value {
	title_, mut pos := text.extract(page, '<title>', '</title>')
	if pos == 0 {
		return value.new_error('TypeError', 'expected string or bytes-like object')
	}
	mut manga_id, mut chapter_id := '', ''
	manga_id, pos = text.extract(page, 'data-mid="', '"', pos)
	chapter_id, pos = text.extract(page, 'data-cid="', '"', pos)
	chapter, sep, minor := text.partition(x.group(1), '.')

	mut manga, mut type_, mut author, mut title := '', '', v(''), ''
	if m := re.re(r'Reading (.+) \(([^)]+)\) Hentai(?: by (.*))? - ([^:]+): (.+) . Page 1 ').match_(title_) {
		manga, type_, title = m.group(1), m.group(2), m.group(5)
		author = if m.has(3) { v(m.group(3)) } else { value.none_ }
	} else {
		x.log.warning("Failed to extract 'manga', 'type', 'author', and 'title' metadata")
	}

	return value.dict({
		'manga':         v(manga)
		'manga_id':      v(text.parse_int(manga_id))
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(sep + minor)
		'chapter_id':    v(text.parse_int(chapter_id))
		'type':          v(type_)
		'author':        author
		'title':         v(title)
		'lang':          v('en')
		'language':      v('English')
	})
}

fn (mut x Hentai2readChapter) images(page string, emit Emit) ! {
	images := text.extr_opt(page, "'images' : ", ',\n') or {
		return value.new_error('TypeError', 'expected string or bytes-like object')
	}
	for part in util.json_loads(images)!.iter()! {
		emit(extractor.image('https://hentaicdn.com/hentai' + part.to_str()!))!
	}
}

struct Hentai2readManga {
	extractor.MangaExtractor
}

fn (mut x Hentai2readManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x Hentai2readManga) chapters(page string) ![]Value {
	mut results := []Value{}

	start := (page.index('itemscope itemtype="http://schema.org/Book') or { -1 }) + 1
	manga, manga_end := text.extract(page, '<span itemprop="name">', '</span>', start)
	mtype, mtype_end := text.extract(page, '<small class="text-danger">[', ']</small>', manga_end)
	manga_id, _ := text.extract(page, 'data-mid="', '"', mtype_end)

	mut pos := mtype_end
	for {
		mut chapter_id, mut url := '', ''
		chapter_id, pos = text.extract(page, ' data-cid="', '"', pos)
		if chapter_id == '' {
			return results
		}
		_, pos = text.extract(page, ' href="', '"', pos)
		url, pos = text.extract(page, ' href="', '"', pos)

		name, end := text.extract(page, '>', '<', pos)
		if end == pos {
			return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
		}
		pos = end
		number, _, title := text.partition(text.strip(text.unescape(name)), ' - ')
		chapter, sep, minor := text.partition(number, '.')

		results << extractor.chapter(url, value.dict({
			'manga':         if manga_end == start { value.none_ } else { v(manga) }
			'manga_id':      v(text.parse_int(manga_id))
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
