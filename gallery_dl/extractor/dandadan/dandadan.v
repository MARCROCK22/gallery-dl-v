// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://dandadan.net/
module dandadan

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?dandadan\.net'

// site is what the classes have in common.
const site = Class{
	category: 'dandadan'
	root:     'https://dandadan.net'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'DandadanChapterExtractor'
		category: 'dandadan'
		root:     'https://dandadan.net'
		pattern:  base_pattern + '(/manga/dandadan-chapter-([^/?#]+)/?)'
		example:  'https://dandadan.net/manga/dandadan-chapter-123/'
		new:      extractor.unported
	},
	Class{
		...site
		name:             'DandadanMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'DandadanChapterExtractor'
		pattern:          base_pattern + '(/)'
		example:          'https://dandadan.net/'
		new:              extractor.unported
	},
]
