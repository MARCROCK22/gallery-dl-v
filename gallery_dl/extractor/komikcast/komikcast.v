// Copyright 2018-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://komikcast.li/
module komikcast

import gallery_dl.extractor { Class }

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
		new:      extractor.unported
	},
	Class{
		...site
		name:             'KomikcastMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'KomikcastChapterExtractor'
		pattern:          base_pattern + '(/(?:komik/)?[^/?#]+/?)\$'
		example:          'https://komikcast.li/komik/TITLE'
		new:              extractor.unported
	},
]
