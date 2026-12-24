// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangayi.com/
module mangayi

import gallery_dl.extractor { Class }
import gallery_dl.value { v }

const base_pattern = r'(?:https?://)?(?:www\.)?mangayi\.com'

// site is what the classes have in common.
const site = Class{
	category: 'mangayi'
	root:     'https://mangayi.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangayiChapterExtractor'
		category: 'mangayi'
		root:     'https://mangayi.com'
		pattern:  base_pattern + r'(/read/[^/?#]+/(?:v(\d+)/)?chapter/\d+[^/?#]*)'
		example:  'https://mangayi.com/read/TITLE/chapter/1/'
		new:      extractor.unported
	},
	Class{
		...site
		name:             'MangayiMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangayiChapterExtractor'
		pattern:          base_pattern + '(/read/[^/?#]+)'
		example:          'https://mangayi.com/read/TITLE/'
		new:              extractor.unported
	},
]
