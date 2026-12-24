// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://comick.io/
module comick

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?comick\.io'

// site is what the classes have in common.
const site = Class{
	category: 'comick'
	root:     'https://comick.io'
}

pub const classes = [
	Class{
		...site
		name:          'ComickCoversExtractor'
		subcategory:   'covers'
		directory_fmt: ['{category}', '{manga}', 'Covers']
		filename_fmt:  '{volume:>02}_{lang}.{extension}'
		archive_fmt:   'c_{id}'
		pattern:       base_pattern + r'/comic/([\w-]+)/cover'
		example:       'https://comick.io/comic/MANGA/cover'
		new:           extractor.unported
	},
	Class{
		...extractor.chapter_class
		name:        'ComickChapterExtractor'
		category:    'comick'
		archive_fmt: '{chapter_hid}_{page}'
		root:        'https://comick.io'
		pattern:     base_pattern + r'/comic/([\w-]+)/(\w+(?:-(?:chapter|volume)-[^/?#]+)?)'
		example:     'https://comick.io/comic/MANGA/ID-chapter-123-en'
		new:         extractor.unported
	},
	Class{
		...site
		name:             'ComickMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		pattern:          base_pattern + r'/comic/([\w-]+)/?(?:\?([^#]+))?'
		example:          'https://comick.io/comic/MANGA'
		new:              extractor.unported
	},
]
