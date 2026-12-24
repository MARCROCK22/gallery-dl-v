// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://pexels.com/
module pexels

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?pexels\.com'

// site is what the classes have in common.
const site = Class{
	category:             'pexels'
	archive_fmt:          '{id}'
	root:                 'https://www.pexels.com'
	request_interval:     '1.0-2.0'
	request_interval_min: 0.5
}

pub const classes = [
	Class{
		...site
		name:          'PexelsCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', 'Collections', '{collection}']
		pattern:       base_pattern + r'/collections/((?:[^/?#]*-)?(\w+))'
		example:       'https://www.pexels.com/collections/SLUG-a1b2c3/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PexelsSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Searches', '{search_tags}']
		pattern:       base_pattern + '/search/([^/?#]+)'
		example:       'https://www.pexels.com/search/QUERY/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PexelsUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '@{user[slug]}']
		pattern:       base_pattern + r'/(@(?:(?:[^/?#]*-)?(\d+)|[^/?#]+))'
		example:       'https://www.pexels.com/@USER-12345/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'PexelsImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/photo/((?:[^/?#]*-)?\d+)'
		example:     'https://www.pexels.com/photo/SLUG-12345/'
		new:         extractor.unported
	},
]
