// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.fanbox.cc/
module fanbox

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?fanbox\.cc'

// site is what the classes have in common.
const site = Class{
	category:      'fanbox'
	directory_fmt: ['{category}', '{creatorId}']
	filename_fmt:  '{id}_{num}.{extension}'
	archive_fmt:   '{id}_{num}'
	root:          'https://www.fanbox.cc'
	browser:       'firefox'
}

pub const classes = [
	Class{
		...site
		name:        'FanboxCreatorExtractor'
		subcategory: 'creator'
		pattern:     r'(?:https?://)?(?:(?!www\.)([\w-]+)\.fanbox\.cc|(?:www\.)?fanbox\.cc/@([\w-]+))(?:/posts)?/?$'
		example:     'https://USER.fanbox.cc/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FanboxTagExtractor'
		subcategory: 'tag'
		pattern:     r'(?:https?://)?(?:(?!www\.)([\w-]+)\.fanbox\.cc|(?:www\.)?fanbox\.cc/@([\w-]+))/tags/([^/?#]+)'
		example:     'https://USER.fanbox.cc/tags/TAG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FanboxPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?(?:(?!www\.)([\w-]+)\.fanbox\.cc|(?:www\.)?fanbox\.cc/@([\w-]+))/posts/(\d+)'
		example:     'https://USER.fanbox.cc/posts/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FanboxHomeExtractor'
		subcategory: 'home'
		pattern:     base_pattern + '/?\$'
		example:     'https://fanbox.cc/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FanboxSupportingExtractor'
		subcategory: 'supporting'
		pattern:     base_pattern + '/home/supporting'
		example:     'https://fanbox.cc/home/supporting'
		new:         extractor.unported
	},
	Class{
		name:        'FanboxRedirectExtractor'
		category:    'fanbox'
		subcategory: 'redirect'
		no_cookies:  true
		pattern:     r'(?:https?://)?(?:www\.)?pixiv\.net/fanbox/creator/(\d+)'
		example:     'https://www.pixiv.net/fanbox/creator/12345'
		new:         extractor.unported
	},
]
