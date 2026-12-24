// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fikfap.com/
module fikfap

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?fikfap\.com'

// site is what the classes have in common.
const site = Class{
	category:      'fikfap'
	directory_fmt: ['{category}', '{author[username]}']
	filename_fmt:  '{postId} {label[:240]}.{extension}'
	archive_fmt:   '{postId}'
	root:          'https://fikfap.com'
}

pub const classes = [
	Class{
		...site
		name:        'FikfapPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(?:user/[^/?#]+/)?post/(\d+)'
		example:     'https://fikfap.com/user/USER/post/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FikfapUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/user/([^/?#]+)'
		example:     'https://fikfap.com/user/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'FikfapHashtagExtractor'
		subcategory:   'hashtag'
		directory_fmt: ['{category}', '{hashtag}']
		pattern:       base_pattern + '/hash/([^/?#]+)'
		example:       'https://fikfap.com/hash/HASH'
		new:           extractor.unported
	},
]
