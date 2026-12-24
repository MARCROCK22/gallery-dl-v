// Copyright 2017-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fanfox.net/
module mangafox

import gallery_dl.extractor { Class }
import gallery_dl.value { v }

const base_pattern = r'(?:https?://)?(?:www\.|m\.)?(?:fanfox\.net|mangafox\.me)'

// site is what the classes have in common.
const site = Class{
	category: 'mangafox'
	root:     'https://m.fanfox.net'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangafoxChapterExtractor'
		category: 'mangafox'
		root:     'https://m.fanfox.net'
		pattern:  base_pattern + r'(/manga/[^/?#]+/((?:v([^/?#]+)/)?c(\d+)([^/?#]*)))'
		example:  'https://fanfox.net/manga/TITLE/v01/c001/1.html'
		new:      extractor.unported
	},
	Class{
		...site
		name:             'MangafoxMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangafoxChapterExtractor'
		pattern:          base_pattern + '(/manga/[^/?#]+)/?\$'
		example:          'https://fanfox.net/manga/TITLE'
		new:              extractor.unported
	},
]
