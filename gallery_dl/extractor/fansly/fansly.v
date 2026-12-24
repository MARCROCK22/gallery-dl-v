// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fansly.com/
module fansly

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?fansly\.com'

// site is what the classes have in common.
const site = Class{
	category:      'fansly'
	directory_fmt: ['{category}', '{account[username]} ({account[id]})']
	filename_fmt:  '{id}_{num}_{file[id]}.{extension}'
	archive_fmt:   '{file[id]}'
	root:          'https://fansly.com'
}

pub const classes = [
	Class{
		...site
		name:        'FanslyPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'https://fansly.com/post/1234567890'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FanslyHomeExtractor'
		subcategory: 'home'
		pattern:     base_pattern + r'/home(?:/(?:subscribed()|list/(\d+)))?'
		example:     'https://fansly.com/home'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FanslyListExtractor'
		subcategory: 'list'
		pattern:     base_pattern + r'/lists/(\d+)'
		example:     'https://fansly.com/lists/1234567890'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FanslyListsExtractor'
		subcategory: 'lists'
		pattern:     base_pattern + '/lists'
		example:     'https://fansly.com/lists'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FanslyCreatorPostsExtractor'
		subcategory: 'creator-posts'
		pattern:     base_pattern + r'/([^/?#]+)/posts(?:/wall/(\d+))?'
		example:     'https://fansly.com/CREATOR/posts'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FanslyCreatorMediaExtractor'
		subcategory: 'creator-media'
		pattern:     base_pattern + r'/([^/?#]+)/media(?:/wall/(\d+))?'
		example:     'https://fansly.com/CREATOR/media'
		new:         extractor.unported
	},
]
