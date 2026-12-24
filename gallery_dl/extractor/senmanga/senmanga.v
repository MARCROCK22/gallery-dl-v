// Copyright 2016-2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://raw.senmanga.com/
module senmanga

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'SenmangaChapterExtractor'
		category: 'senmanga'
		root:     'https://raw.senmanga.com'
		pattern:  r'(?:https?://)?raw\.senmanga\.com(/[^/?#]+/[^/?#]+)'
		example:  'https://raw.senmanga.com/MANGA/CHAPTER'
		new:      fn () Site {
			return &SenmangaChapter{}
		}
	},
]

struct SenmangaChapter {
	extractor.GalleryExtractor
}

fn (mut x SenmangaChapter) init() ! {
	x.session.headers.set('Referer', x.page_url)

	// select "All pages" viewer
	x.cookies.set('viewer', '1', 'raw.senmanga.com')
}

fn (mut x SenmangaChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x SenmangaChapter) metadata(page string) !Value {
	title := text.extr(page, '<title>', '</title>')
	manga, _, chapter := text.partition(title, ' - Chapter ')

	return value.dict({
		'manga':         v(text.unescape(manga).replace('-', ' '))
		'chapter':       v(chapter.all_before(' - Page '))
		'chapter_minor': v('')
		'lang':          v('ja')
		'language':      v('Japanese')
	})
}

fn (mut x SenmangaChapter) images(page string, emit Emit) ! {
	for url in text.extract_iter(page, '<img class="picture" src="', '"') {
		emit(extractor.image(text.ensure_http_scheme(url)))!
	}
}
