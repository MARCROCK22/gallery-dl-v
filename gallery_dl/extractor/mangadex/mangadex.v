// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangadex.org/
module mangadex

import gallery_dl.extractor { Class }
import gallery_dl.util

const base_pattern = r'(?:https?://)?(?:www\.)?mangadex\.(?:org|cc)'

// site is what the classes have in common.
const site = Class{
	category:      'mangadex'
	directory_fmt: ['{category}', '{manga}',
		'{volume:?v/ />02}c{chapter:>03}{chapter_minor}{title:?: //}']
	filename_fmt:  '{manga}_c{chapter:>03}{chapter_minor}_{page:>03}.{extension}'
	archive_fmt:   '{chapter_id}_{page}'
	root:          'https://mangadex.org'
	useragent:     util.useragent_gallerydl
}

pub const classes = [
	Class{
		...site
		name:          'MangadexCoversExtractor'
		subcategory:   'covers'
		directory_fmt: ['{category}', '{manga}', 'Covers']
		filename_fmt:  '{volume:>02}_{lang}.{extension}'
		archive_fmt:   'c_{cover_id}'
		pattern:       base_pattern + r'/(?:title|manga)/(?!follows|feed$)([0-9a-f-]+)(?:/[^/?#]+)?\?tab=art'
		example:       'https://mangadex.org/title/01234567-89ab-cdef-0123-456789abcdef?tab=art'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'MangadexChapterExtractor'
		subcategory: 'chapter'
		pattern:     base_pattern + '/chapter/([0-9a-f-]+)'
		example:     'https://mangadex.org/chapter/01234567-89ab-cdef-0123-456789abcdef'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MangadexMangaExtractor'
		subcategory: 'manga'
		pattern:     base_pattern + '/(?:title|manga)/(?!follows|feed\$)([0-9a-f-]+)'
		example:     'https://mangadex.org/title/01234567-89ab-cdef-0123-456789abcdef'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MangadexFeedExtractor'
		subcategory: 'feed'
		pattern:     base_pattern + '/titles?/feed\$()'
		example:     'https://mangadex.org/title/feed'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MangadexFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + r'/titles?/follows(?:\?([^#]+))?$'
		example:     'https://mangadex.org/title/follows'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MangadexListExtractor'
		subcategory: 'list'
		pattern:     base_pattern + r'/list/([0-9a-f-]+)(?:/[^/?#]*)?(?:\?tab=(\w+))?'
		example:     'https://mangadex.org/list/01234567-89ab-cdef-0123-456789abcdef/NAME'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MangadexAuthorExtractor'
		subcategory: 'author'
		pattern:     base_pattern + '/author/([0-9a-f-]+)'
		example:     'https://mangadex.org/author/01234567-89ab-cdef-0123-456789abcdef/NAME'
		new:         extractor.unported
	},
]
