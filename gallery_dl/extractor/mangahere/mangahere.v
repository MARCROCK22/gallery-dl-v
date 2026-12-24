// Copyright 2015-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.mangahere.cc/
module mangahere

import gallery_dl.extractor { Class }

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
		new:      extractor.unported
	},
	Class{
		...site
		name:             'MangahereMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangahereChapterExtractor'
		pattern:          r'(?:https?://)?(?:www\.|m\.)?mangahere\.c[co](/manga/[^/?#]+/?)(?:#.*)?$'
		example:          'https://www.mangahere.cc/manga/TITLE'
		new:              extractor.unported
	},
]
