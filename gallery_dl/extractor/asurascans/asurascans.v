// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://asurascans.com/
module asurascans

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?asurascans\.com'

// site is what the classes have in common.
const site = Class{
	category:       'asurascans'
	root:           'https://asurascans.com'
	cookies_domain: '.asurascans.com'
	browser:        'firefox'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:           'AsurascansChapterExtractor'
		category:       'asurascans'
		root:           'https://asurascans.com'
		cookies_domain: '.asurascans.com'
		browser:        'firefox'
		pattern:        base_pattern + '(/comics/[^/?#]+/chapters?/[^/?#]+)'
		example:        'https://asurascans.com/comics/TITLE/chapter/1'
		new:            extractor.unported
	},
	Class{
		...site
		name:             'AsurascansMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'AsurascansChapterExtractor'
		pattern:          base_pattern + '(/comics/[^/?#]+)/?\$'
		example:          'https://asurascans.com/comics/TITLE'
		new:              extractor.unported
	},
]
