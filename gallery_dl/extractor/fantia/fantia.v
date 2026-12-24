// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fantia.jp/
module fantia

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:      'fantia'
	directory_fmt: ['{category}', '{fanclub_id}']
	filename_fmt:  '{post_id}_{file_id}.{extension}'
	archive_fmt:   '{post_id}_{file_id}'
	root:          'https://fantia.jp'
}

pub const classes = [
	Class{
		...site
		name:        'FantiaCreatorExtractor'
		subcategory: 'creator'
		pattern:     r'(?:https?://)?(?:www\.)?fantia\.jp/fanclubs/(\d+)'
		example:     'https://fantia.jp/fanclubs/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FantiaPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?(?:www\.)?fantia\.jp/posts/(\d+)'
		example:     'https://fantia.jp/posts/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FantiaSupportingExtractor'
		subcategory: 'supporting'
		pattern:     r'(?:https?://)?(?:www\.)?fantia\.jp/mypage/users/plans(?:\?type=((?:not_)?free))?'
		example:     'https://fantia.jp/mypage/users/plans'
		new:         extractor.unported
	},
]
