// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://compare.bakashots.me/
module bakashots

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?compare\.bakashots\.me'

// site is what the classes have in common.
const site = Class{
	category: 'bakashots'
	root:     'https://compare.bakashots.me'
}

pub const classes = [
	Class{
		...site
		name:          'BakashotsComparisonExtractor'
		subcategory:   'comparison'
		directory_fmt: ['{category}', '{set_id} {title}']
		filename_fmt:  '{num:>02}.{extension}'
		archive_fmt:   '{set_id}_{num}'
		pattern:       base_pattern + r'(/compare\.php\?setId=(\d+))'
		example:       'https://compare.bakashots.me/compare.php?setId=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'BakashotsSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search\.php\?([^#]+)'
		example:     'https://compare.bakashots.me/search.php?searchTherms=QUERY'
		new:         extractor.unported
	},
]
