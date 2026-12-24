// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://allporncomic.com/
module allporncomic

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?allporncomic\.com'

// site is what the classes have in common.
const site = Class{
	category: 'allporncomic'
	root:     'https://allporncomic.com'
}

pub const classes = [
	Class{
		...site
		name:          'AllporncomicChapterExtractor'
		subcategory:   'chapter'
		directory_fmt: ['{category}', '{path[:-1]:I}', '{title}']
		filename_fmt:  '{page:>03}.{extension}'
		archive_fmt:   '{manga_id}_{chapter_id}_{page}'
		enum_key:      'page'
		pattern:       base_pattern + r'(/porncomic/([^/?#]+)/(\d+(?:-\d+)?)?([^/?#]+))'
		example:       'https://allporncomic.com/porncomic/MANGA/123-TITLE/'
		new:           extractor.unported
	},
	Class{
		...site
		name:             'AllporncomicMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'AllporncomicChapterExtractor'
		pattern:          base_pattern + '/porncomic/([^/?#]+)'
		example:          'https://allporncomic.com/porncomic/MANGA/'
		new:              extractor.unported
	},
	Class{
		...site
		name:        'AllporncomicTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'(/(?:porncomic-)?(?:genre|series|group|artist|characters)/[^/?#]+(?:/page/\d+)?)(/?\?[^#]+)?'
		example:     'https://allporncomic.com/porncomic-genre/GENRE/'
		new:         extractor.unported
	},
]
