// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tenor.com/
module tenor

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?tenor\.com/(?:\w\w(?:-\w\w)?/)?'

// site is what the classes have in common.
const site = Class{
	category:         'tenor'
	filename_fmt:     '{id}{title:? //}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://tenor.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'TenorImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'view/(?:[^/?#]*-)?(\d+)'
		example:     'https://tenor.com/view/SLUG-1234567890'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'TenorSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + 'search/([^/?#]+)'
		example:       'https://tenor.com/search/QUERY'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'TenorUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '@{user[username]}']
		pattern:       base_pattern + '(?:users|official)/([^/?#]+)'
		example:       'https://tenor.com/users/USER'
		new:           extractor.unported
	},
]
