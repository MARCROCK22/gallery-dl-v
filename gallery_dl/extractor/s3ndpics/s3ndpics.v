// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://s3nd.pics/
module s3ndpics

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?s3nd\.pics'

// site is what the classes have in common.
const site = Class{
	category:      's3ndpics'
	directory_fmt: ['{category}', '{user[username]}', '{date} {title:?/ /}({id})']
	filename_fmt:  '{num:>02}.{extension}'
	archive_fmt:   '{id}_{num}'
	root:          'https://s3nd.pics'
}

pub const classes = [
	Class{
		...site
		name:        'S3ndpicsPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/post/([0-9a-f]+)'
		example:     'https://s3nd.pics/post/0123456789abcdef01234567'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'S3ndpicsUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/user/(\w+)'
		example:     'https://s3nd.pics/user/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'S3ndpicsSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search/?\?([^#]+)'
		example:     'https://s3nd.pics/search?QUERY'
		new:         extractor.unported
	},
]
