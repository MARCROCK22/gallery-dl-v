// Copyright 2024-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://ci-en.net/
module cien

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?ci-en\.(?:net|dlsite\.com)'

// site is what the classes have in common.
const site = Class{
	category:         'cien'
	root:             'https://ci-en.net'
	request_interval: '1.0-2.0'
}

pub const classes = [
	Class{
		...site
		name:          'CienArticleExtractor'
		subcategory:   'article'
		directory_fmt: ['{category}', '{author[name]}', '{post_id} {name}']
		filename_fmt:  '{num:>02} {filename}.{extension}'
		archive_fmt:   '{post_id}_{num}'
		pattern:       base_pattern + r'/creator/(\d+)/article/(\d+)'
		example:       'https://ci-en.net/creator/123/article/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'CienCreatorExtractor'
		subcategory: 'creator'
		pattern:     base_pattern + r'/creator/(\d+)(?:/article(?:\?([^#]+))?)?/?$'
		example:     'https://ci-en.net/creator/123'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CienRecentExtractor'
		subcategory: 'recent'
		pattern:     base_pattern + r'/mypage/recent(?:\?([^#]+))?'
		example:     'https://ci-en.net/mypage/recent'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CienFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/mypage/subscription(/following)?'
		example:     'https://ci-en.net/mypage/subscription'
		new:         extractor.unported
	},
]
