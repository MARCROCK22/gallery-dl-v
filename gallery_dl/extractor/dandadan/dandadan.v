// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://dandadan.net/
module dandadan

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:w(?:\d+|ww)\.)?dandadan\.net'

// site is what the classes have in common.
const site = Class{
	category: 'dandadan'
	root:     'https://w6.dandadan.net'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'DandadanChapterExtractor'
		category: 'dandadan'
		root:     'https://w6.dandadan.net'
		pattern:  base_pattern + '(/manga/dandadan-chapter-([^/?#]+)/?)'
		example:  'https://dandadan.net/manga/dandadan-chapter-123/'
		new:      fn () Site {
			return &DandadanChapter{}
		}
	},
	Class{
		...site
		name:             'DandadanMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'DandadanChapterExtractor'
		pattern:          base_pattern + '(/)'
		example:          'https://dandadan.net/'
		new:              fn () Site {
			return &DandadanManga{}
		}
	},
]

struct DandadanChapter {
	extractor.GalleryExtractor
}

fn (mut x DandadanChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x DandadanChapter) metadata(page string) !Value {
	chapter, sep, minor := text.partition(text.extr(page, 'hapter ', ' - '), '.')
	return value.dict({
		'manga':         v('Dandadan')
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(sep + minor)
		'lang':          v('en')
	})
}

fn (mut x DandadanChapter) images(page string, emit Emit) ! {
	figures := text.extract_iter(page, '<figure', '</figure>')
	for figure in figures {
		emit(extractor.image(text.extr(figure, 'src="', '"')))!
	}

	if figures.len > 0 {
		return
	}

	for src in text.extract_iter(page, '<img decoding="async" class="aligncenter" src="', '"') {
		emit(extractor.image(src))!
	}
}

struct DandadanManga {
	extractor.MangaExtractor
}

fn (mut x DandadanManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x DandadanManga) chapters(page string) ![]Value {
	data := new_dict()
	return text.extract_iter(page, '<li id="su-post', '</li>').map(extractor.chapter(text.extr(it,
		'href="', '"'), data))
}
