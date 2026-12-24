// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://comicvine.gamespot.com/
module comicvine

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'ComicvineTagExtractor'
		category:      'comicvine'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{tag}']
		archive_fmt:   '{id}'
		root:          'https://comicvine.gamespot.com'
		pattern:       r'(?:https?://)?comicvine\.gamespot\.com(/([^/?#]+)/(\d+-\d+)/images/.*)'
		example:       'https://comicvine.gamespot.com/TAG/123-45/images/'
		new:           extractor.unported
	},
]
