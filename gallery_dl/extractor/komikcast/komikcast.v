// Copyright 2018-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://komikcast.li/
module komikcast

import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?komikcast\d*\.(?:l(?:i|a|ol)|com|cz|site|mo?e)'

// site is what the classes have in common.
const site = Class{
	category: 'komikcast'
	root:     'https://komikcast.li'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'KomikcastChapterExtractor'
		category: 'komikcast'
		root:     'https://komikcast.li'
		pattern:  base_pattern + '(/chapter/[^/?#]+/)'
		example:  'https://komikcast.li/chapter/TITLE/'
		new:      fn () Site {
			return &KomikcastChapter{}
		}
	},
	Class{
		...site
		name:             'KomikcastMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'KomikcastChapterExtractor'
		pattern:          base_pattern + '(/(?:komik/)?[^/?#]+/?)\$'
		example:          'https://komikcast.li/komik/TITLE'
		new:              fn () Site {
			return &KomikcastManga{}
		}
	},
]

// parse_chapter_string parses a 'chapter_string' value.
fn parse_chapter_string(chapter_string string) !Value {
	data := new_dict()

	m := re.re(r'(?:(.*) Chapter )?0*(\d+)([^ ]*)(?: (?:- )?(.+))?').match_(text.unescape(chapter_string)) or {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'groups'")
	}
	manga, chapter, title := m.group(1), m.group(2), m.group(4)
	data.set('chapter_minor', m.group(3))

	if manga != '' {
		data.set('manga', manga.all_before(' Chapter '))
	}
	if title != '' && !text.lower(title).starts_with('bahasa indonesia') {
		data.set('title', text.strip(title))
	} else {
		data.set('title', '')
	}
	data.set('chapter', text.parse_int(chapter))
	data.set('lang', 'id')
	data.set('language', 'Indonesian')

	return data
}

struct KomikcastChapter {
	extractor.GalleryExtractor
}

fn (mut x KomikcastChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x KomikcastChapter) metadata(page string) !Value {
	return parse_chapter_string(text.extr(page, '<title>', ' - Komikcast<'))!
}

fn (mut x KomikcastChapter) images(page string, emit Emit) ! {
	readerarea := text.extr(page, '<div class="main-reading-area', '</div')
	for url in re.re('<img[^>]* src=["\']([^"\']+)').findall(readerarea) {
		emit(extractor.image(text.unescape(url)))!
	}
}

struct KomikcastManga {
	extractor.MangaExtractor
}

fn (mut x KomikcastManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x KomikcastManga) chapters(page string) ![]Value {
	mut results := []Value{}
	data := x.metadata(page)!

	for item in text.extract_iter(page, '<a class="chapter-link-item" href="', '</a') {
		url, _, chapter_string := text.rpartition(item, '">Chapter')
		chapter, sep, minor := text.partition(text.strip(chapter_string), '.')
		data.set('chapter', text.parse_int(chapter))
		data.set('chapter_minor', sep + minor)
		results << extractor.chapter(url, data.copy())
	}
	return results
}

// metadata returns a dict with general metadata.
fn (mut x KomikcastManga) metadata(page string) !Value {
	manga, mut pos := text.extract(page, '<title>', ' - Komikcast<')
	if pos == 0 {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}
	mut genres, mut author, mut mtype := '', '', ''
	genres, pos = text.extract(page, 'class="komik_info-content-genre">', '</span>', pos)
	author, pos = text.extract(page, '>Author:', '</span>', pos)
	mtype, pos = text.extract(page, '>Type:', '</span>', pos)

	return value.dict({
		'manga':  v(text.unescape(manga))
		'genres': v(text.split_html(genres))
		'author': v(text.remove_html(author))
		'type':   v(text.remove_html(mtype))
	})
}
