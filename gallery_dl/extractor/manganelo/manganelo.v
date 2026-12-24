// Copyright 2020 Jake Mannens
// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.mangakakalot.gg/ and mirror sites
module manganelo

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('manganelo', [
	Instance{
		category: 'nelomanga'
		root:     'https://www.nelomanga.net'
		pattern:  r'(?:www\.)?nelomanga\.net'
	},
	Instance{
		category: 'natomanga'
		root:     'https://www.natomanga.com'
		pattern:  r'(?:www\.)?natomanga\.com'
	},
	Instance{
		category: 'manganato'
		root:     'https://www.manganato.gg'
		pattern:  r'(?:www\.)?manganato\.gg'
	},
	Instance{
		category: 'mangakakalot'
		root:     'https://www.mangakakalot.gg'
		pattern:  r'(?:www\.)?mangakakalot\.gg'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'manganelo'
	family:       family
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:         'ManganeloChapterExtractor'
		basecategory: 'manganelo'
		family:       family
		pattern:      '(/manga/[^/?#]+/chapter-[^/?#]+)'
		example:      'https://www.mangakakalot.gg/manga/MANGA_NAME/chapter-123'
		new:          extractor.unported
	},
	Class{
		...extractor.manga_class
		name:         'ManganeloMangaExtractor'
		basecategory: 'manganelo'
		chapterclass: 'ManganeloChapterExtractor'
		family:       family
		pattern:      '(/manga/[^/?#]+)\$'
		example:      'https://www.mangakakalot.gg/manga/MANGA_NAME'
		new:          extractor.unported
	},
	Class{
		...site
		name:        'ManganeloBookmarkExtractor'
		subcategory: 'bookmark'
		pattern:     '/bookmark'
		example:     'https://www.mangakakalot.gg/bookmark'
		new:         extractor.unported
	},
]
