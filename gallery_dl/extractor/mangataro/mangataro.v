// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangataro.org/
module mangataro

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?mangataro\.org'

// site is what the classes have in common.
const site = Class{
	category: 'mangataro'
	root:     'https://mangataro.org'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangataroChapterExtractor'
		category: 'mangataro'
		root:     'https://mangataro.org'
		pattern:  base_pattern + r'(/read/([^/?#]+)/(?:[^/?#]*-)?(\d+))'
		example:  'https://mangataro.org/read/MANGA/ch123-12345'
		new:      extractor.unported
	},
	Class{
		...site
		name:             'MangataroMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangataroChapterExtractor'
		pattern:          base_pattern + '/manga/([^/?#]+)'
		example:          'https://mangataro.org/manga/MANGA'
		new:              extractor.unported
	},
]
