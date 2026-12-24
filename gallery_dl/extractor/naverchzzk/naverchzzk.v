// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://chzzk.naver.com/
module naverchzzk

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:      'naver-chzzk'
	directory_fmt: ['{category}', '{user[userNickname]}']
	filename_fmt:  '{uid}_{id}_{num}.{extension}'
	archive_fmt:   '{uid}_{id}_{num}'
}

pub const classes = [
	Class{
		...site
		name:        'NaverChzzkCommentExtractor'
		subcategory: 'comment'
		pattern:     r'(?:https?://)?chzzk\.naver\.com/(\w+)/community/detail/(\d+)'
		example:     'https://chzzk.naver.com/0123456789abcdef/community/detail/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:             'NaverChzzkCommunityExtractor'
		subcategory:      'community'
		request_interval: '0.5-1.5'
		pattern:          r'(?:https?://)?chzzk\.naver\.com/(\w+)/community'
		example:          'https://chzzk.naver.com/0123456789abcdef/community'
		new:              extractor.unported
	},
]
