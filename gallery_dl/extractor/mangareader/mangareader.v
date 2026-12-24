// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangareader.to/
module mangareader

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?mangareader\.to'

// site is what the classes have in common.
const site = Class{
	category: 'mangareader'
	root:     'https://mangareader.to'
}

pub const classes = [
	Class{
		...site
		name:          'MangareaderChapterExtractor'
		subcategory:   'chapter'
		directory_fmt: ['{category}', '{manga}',
			'{volume:?v/ />02}{chapter:?c//>03}{chapter_minor:?//}{title:?: //}']
		filename_fmt:  '{manga}{volume:?_v//>02}{chapter:?_c//>03}{chapter_minor:?//}_{page:>03}.{extension}'
		archive_fmt:   '{manga_id}_{chapter_id}_{page}'
		enum_key:      'page'
		pattern:       base_pattern + r'/read/([\w-]+-\d+)/([^/?#]+)/(chapter|volume)-(\d+[^/?#]*)'
		example:       'https://mangareader.to/read/MANGA-123/LANG/chapter-123'
		new:           extractor.unported
	},
	Class{
		...site
		name:             'MangareaderMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangareaderChapterExtractor'
		pattern:          base_pattern + r'/([\w-]+-\d+)'
		example:          'https://mangareader.to/MANGA-123'
		new:              extractor.unported
	},
]
