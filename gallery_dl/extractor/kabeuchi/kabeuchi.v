// Copyright 2020-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://kabe-uchiroom.com/
module kabeuchi

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'KabeuchiUserExtractor'
		category:      'kabeuchi'
		subcategory:   'user'
		directory_fmt: ['{category}', '{twitter_user_id} {twitter_id}']
		filename_fmt:  '{id}_{num:>02}{title:?_//}.{extension}'
		archive_fmt:   '{id}_{num}'
		root:          'https://kabe-uchiroom.com'
		pattern:       r'(?:https?://)?kabe-uchiroom\.com/mypage/?\?id=(\d+)'
		example:       'https://kabe-uchiroom.com/mypage/?id=12345'
		new:           extractor.unported
	},
]
