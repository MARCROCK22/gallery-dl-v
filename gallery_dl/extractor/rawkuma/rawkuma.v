// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://rawkuma.net/
module rawkuma

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?rawkuma\.(?:net|com)'

// site is what the classes have in common.
const site = Class{
	category: 'rawkuma'
	root:     'https://rawkuma.net'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:        'RawkumaChapterExtractor'
		category:    'rawkuma'
		archive_fmt: '{chapter_id}_{page}'
		root:        'https://rawkuma.net'
		pattern:     base_pattern + r'(/manga/[^/?#]+/chapter-\d+(?:.\d+)?\.(\d+))'
		example:     'https://rawkuma.net/manga/7TITLE/chapter-123.321'
		new:         extractor.unported
	},
	Class{
		...site
		name:             'RawkumaMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'RawkumaChapterExtractor'
		pattern:          base_pattern + '/manga/([^/?#]+)'
		example:          'https://rawkuma.net/manga/TITLE/'
		new:              extractor.unported
	},
]
