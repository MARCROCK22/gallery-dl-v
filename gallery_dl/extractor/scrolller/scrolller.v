// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://scrolller.com/
module scrolller

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?scrolller\.com'

// site is what the classes have in common.
const site = Class{
	category:         'scrolller'
	directory_fmt:    ['{category}', '{subredditTitle}']
	filename_fmt:     '{id}{num:?_//>03}{title:? //[:230]}.{extension}'
	archive_fmt:      '{id}_{num}'
	root:             'https://scrolller.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'ScrolllerSubredditExtractor'
		subcategory: 'subreddit'
		pattern:     base_pattern + r'(/r/[^/?#]+)(?:/?\?([^#]+))?'
		example:     'https://scrolller.com/r/SUBREDDIT'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'ScrolllerUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', 'User', '{posted_by}']
		pattern:       base_pattern + r'/reddit-user/([^/?#]+)(?:/?\?([^#]+))?'
		example:       'https://scrolller.com/reddit-user/USER'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ScrolllerFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/following'
		example:     'https://scrolller.com/following'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ScrolllerPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/(?!r/|following\$)([^/?#]+)'
		example:     'https://scrolller.com/TITLE-SLUG-a1b2c3d4f5'
		new:         extractor.unported
	},
]
