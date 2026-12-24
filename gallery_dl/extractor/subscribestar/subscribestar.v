// Copyright 2020-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.subscribestar.com/
module subscribestar

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?subscribestar\.(com|adult)'

// site is what the classes have in common.
const site = Class{
	category:       'subscribestar'
	directory_fmt:  ['{category}', '{author_name}']
	filename_fmt:   '{post_id}_{id}.{extension}'
	archive_fmt:    '{id}'
	root:           'https://www.subscribestar.com'
	cookies_domain: '.subscribestar.com'
}

pub const classes = [
	Class{
		...site
		name:        'SubscribestarUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?!posts/)([^/?#]+)(?:\?([^#]+))?'
		example:     'https://www.subscribestar.com/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SubscribestarPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/posts/(\d+)'
		example:     'https://www.subscribestar.com/posts/12345'
		new:         extractor.unported
	},
]
