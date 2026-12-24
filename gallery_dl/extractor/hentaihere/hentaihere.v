// Copyright 2016-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hentaihere.com/
module hentaihere

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'hentaihere'
	root:     'https://hentaihere.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:        'HentaihereChapterExtractor'
		category:    'hentaihere'
		archive_fmt: '{chapter_id}_{page}'
		root:        'https://hentaihere.com'
		pattern:     r'(?:https?://)?(?:www\.)?hentaihere\.com/m/S(\d+)/([^/?#]+)'
		example:     'https://hentaihere.com/m/S12345/1/1/'
		new:         extractor.unported
	},
	Class{
		...site
		name:             'HentaihereMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'HentaihereChapterExtractor'
		pattern:          r'(?:https?://)?(?:www\.)?hentaihere\.com(/m/S\d+)/?$'
		example:          'https://hentaihere.com/m/S12345'
		new:              extractor.unported
	},
]
