// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://kaliscan.me/
module kaliscan

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?kaliscan\.me'

// site is what the classes have in common.
const site = Class{
	category: 'kaliscan'
	root:     'https://kaliscan.me'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'KaliscanChapterExtractor'
		category: 'kaliscan'
		root:     'https://kaliscan.me'
		pattern:  base_pattern + r'(/manga/([\w-]+)/chapter-([\d.]+))'
		example:  'https://kaliscan.me/manga/ID-MANGA/chapter-1'
		new:      extractor.unported
	},
	Class{
		...site
		name:             'KaliscanMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'KaliscanChapterExtractor'
		pattern:          base_pattern + r'(/manga/([\w-]+))/?$'
		example:          'https://kaliscan.me/manga/ID-MANGA'
		new:              extractor.unported
	},
]
