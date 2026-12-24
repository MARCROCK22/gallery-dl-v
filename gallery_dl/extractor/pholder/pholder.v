// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://pholder.com/
module pholder

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?pholder\.com'

// site is what the classes have in common.
const site = Class{
	category:         'pholder'
	directory_fmt:    ['{category}', '{subredditTitle}']
	filename_fmt:     '{id}{gallery_id:? / /}{title:? //[:225]}.{extension}'
	archive_fmt:      '{id}_{filename}_{gallery_id:? / /}'
	root:             'https://pholder.com'
	referer:          false
	request_interval: '2.0-4.0'
}

pub const classes = [
	Class{
		...site
		name:        'PholderSubredditExtractor'
		subcategory: 'subreddit'
		pattern:     base_pattern + r'(/r/([^/?#]+))(?:/?\?([^#]+))?'
		example:     'https://pholder.com/r/SUBREDDIT'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PholderUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'(/u/[^/?#]+)(?:/?\?([^#]+))?'
		example:     'https://www.pholder.com/u/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PholderSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + '/(.*)'
		example:     'https://www.pholder.com/SEARCH'
		new:         extractor.unported
	},
]
