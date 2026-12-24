// Copyright 2016-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hentai2read.com/
module hentai2read

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'hentai2read'
	root:     'https://hentai2read.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:        'Hentai2readChapterExtractor'
		category:    'hentai2read'
		archive_fmt: '{chapter_id}_{page}'
		root:        'https://hentai2read.com'
		pattern:     r'(?:https?://)?(?:www\.)?hentai2read\.com(/[^/?#]+/([^/?#]+))'
		example:     'https://hentai2read.com/TITLE/1/'
		new:         extractor.unported
	},
	Class{
		...site
		name:             'Hentai2readMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'Hentai2readChapterExtractor'
		pattern:          r'(?:https?://)?(?:www\.)?hentai2read\.com(/[^/?#]+)/?$'
		example:          'https://hentai2read.com/TITLE/'
		new:              extractor.unported
	},
]
