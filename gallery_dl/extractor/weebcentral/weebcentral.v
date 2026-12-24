// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://weebcentral.com/
module weebcentral

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?weebcentral\.com'

// site is what the classes have in common.
const site = Class{
	category:         'weebcentral'
	root:             'https://weebcentral.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:             'WeebcentralChapterExtractor'
		category:         'weebcentral'
		root:             'https://weebcentral.com'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'(/chapters/(\w+))'
		example:          'https://weebcentral.com/chapters/01JHABCDEFGHIJKLMNOPQRSTUV'
		new:              extractor.unported
	},
	Class{
		...site
		name:             'WeebcentralMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'WeebcentralChapterExtractor'
		pattern:          base_pattern + r'/series/(\w+)'
		example:          'https://weebcentral.com/series/01J7ABCDEFGHIJKLMNOPQRSTUV/TITLE'
		new:              extractor.unported
	},
]
