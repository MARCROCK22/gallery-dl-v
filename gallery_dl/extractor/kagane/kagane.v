// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://kagane.org/
module kagane

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?kagane\.(?:si|cx|moe|net|to|org)'

// site is what the classes have in common.
const site = Class{
	category: 'kagane'
	root:     'https://kagane.si'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'KaganeChapterExtractor'
		category: 'kagane'
		root:     'https://kagane.si'
		pattern:  base_pattern + r'(/series/([\w-]+)/reader/([\w-]+))'
		example:  'https://kagane.si/series/MANGA_ID/reader/CHAPTER_ID'
		new:      extractor.unported
	},
	Class{
		...site
		name:             'KaganeMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'KaganeChapterExtractor'
		reverse:          false
		pattern:          base_pattern + r'/series/([\w-]+)'
		example:          'https://kagane.si/series/MANGA_ID'
		new:              extractor.unported
	},
]
