// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://weebdex.org/
module weebdex

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?weebdex\.org'

// site is what the classes have in common.
const site = Class{
	category:         'weebdex'
	root:             'https://weebdex.org'
	request_interval: '0.2'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:             'WeebdexChapterExtractor'
		category:         'weebdex'
		archive_fmt:      '{chapter_id}_{version}_{page}'
		root:             'https://weebdex.org'
		request_interval: '0.2'
		pattern:          base_pattern + r'/chapter/(\w+)'
		example:          'https://weebdex.org/chapter/ID/PAGE'
		new:              extractor.unported
	},
	Class{
		...site
		name:             'WeebdexMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'WeebdexChapterExtractor'
		reverse:          false
		pattern:          base_pattern + r'/title/(\w+)(?:/[^/?#]+/?\?([^#]+))?'
		example:          'https://weebdex.org/title/ID/SLUG'
		new:              extractor.unported
	},
]
