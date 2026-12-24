// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://manga.madokami.al/
module madokami

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'MadokamiMangaExtractor'
		category:      'madokami'
		subcategory:   'manga'
		directory_fmt: ['{category}', '{manga}']
		archive_fmt:   '{chapter_id}'
		root:          'https://manga.madokami.al'
		pattern:       r'(?:https?://)?manga\.madokami\.al/Manga/(\w/\w{2}/\w{4}/.+)'
		example:       'https://manga.madokami.al/Manga/A/AB/ABCD/ABCDE_TITLE'
		new:           extractor.unported
	},
]
