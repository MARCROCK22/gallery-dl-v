// Copyright 2023-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://lexica.art/
module lexica

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'LexicaSearchExtractor'
		category:      'lexica'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   '{id}'
		root:          'https://lexica.art'
		pattern:       r'(?:https?://)?lexica\.art/?\?q=([^&#]+)'
		example:       'https://lexica.art/?q=QUERY'
		new:           extractor.unported
	},
]
