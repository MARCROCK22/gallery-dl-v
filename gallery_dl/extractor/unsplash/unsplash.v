// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://unsplash.com/
module unsplash

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?unsplash\.com'

// site is what the classes have in common.
const site = Class{
	category:      'unsplash'
	directory_fmt: ['{category}', '{user[username]}']
	filename_fmt:  '{id}.{extension}'
	archive_fmt:   '{id}'
	root:          'https://unsplash.com'
}

pub const classes = [
	Class{
		...site
		name:        'UnsplashImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + '/photos/([^/?#]+)'
		example:     'https://unsplash.com/photos/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'UnsplashUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/@(\w+)/?$'
		example:     'https://unsplash.com/@USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'UnsplashFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     base_pattern + r'/@(\w+)/likes'
		example:     'https://unsplash.com/@USER/likes'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'UnsplashCollectionExtractor'
		subcategory: 'collection'
		pattern:     base_pattern + '/collections/([^/?#]+)(?:/([^/?#]+))?'
		example:     'https://unsplash.com/collections/12345/TITLE'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'UnsplashSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/s/photos/([^/?#]+)(?:\?([^#]+))?'
		example:     'https://unsplash.com/s/photos/QUERY'
		new:         extractor.unported
	},
]
