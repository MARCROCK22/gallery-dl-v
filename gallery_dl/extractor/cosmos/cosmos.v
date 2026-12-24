// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.cosmos.so/
module cosmos

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?cosmos\.so'

// site is what the classes have in common.
const site = Class{
	category:     'cosmos'
	filename_fmt: '{id}{num:?_//}_{filename}.{extension}'
	archive_fmt:  '{id}_{filename}'
	root:         'https://www.cosmos.so'
}

pub const classes = [
	Class{
		...site
		name:        'CosmosElementExtractor'
		subcategory: 'element'
		pattern:     base_pattern + r'/e/(\d+)'
		example:     'https://cosmos.so/e/1234567890'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'CosmosSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search_tags}']
		pattern:       base_pattern + '/search/elements/([^/?#]+)'
		example:       'https://www.cosmos.so/search/elements/QUERY'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'CosmosCollectionsExtractor'
		subcategory: 'collections'
		pattern:     base_pattern + r'/([^/?#]+)/collections(?:$|\?|#)'
		example:     'https://cosmos.so/USER/collections'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'CosmosCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{user[username]} ({user[id]})',
			'{collection[name]} ({collection[id]})']
		pattern:       base_pattern + '/([^/?#]+)/([^/?#]+)'
		example:       'https://cosmos.so/USER/COLLECTION'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'CosmosUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user[username]} ({user[id]})']
		pattern:       base_pattern + '/([^/?#]+)'
		example:       'https://cosmos.so/USER'
		new:           extractor.unported
	},
]
