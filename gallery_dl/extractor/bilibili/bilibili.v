// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.bilibili.com/
module bilibili

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:         'bilibili'
	root:             'https://www.bilibili.com'
	request_interval: '3.0-6.0'
}

pub const classes = [
	Class{
		...site
		name:          'BilibiliArticleExtractor'
		subcategory:   'article'
		directory_fmt: ['{category}', '{username}']
		filename_fmt:  '{id}_{num}{suffix}.{extension}'
		archive_fmt:   '{id}_{num}{suffix}'
		pattern:       r'(?:https?://)?(?:t\.bilibili\.com|(?:www\.)?bilibili.com/opus)/(\d+)'
		example:       'https://www.bilibili.com/opus/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'BilibiliUserArticlesExtractor'
		subcategory: 'user-articles'
		pattern:     r'(?:https?://)?space\.bilibili\.com/(\d+)/(?:article|upload/opus|dynamic)'
		example:     'https://space.bilibili.com/12345/article'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BilibiliUserArticlesFavoriteExtractor'
		subcategory: 'user-articles-favorite'
		pattern:     r'(?:https?://)?space\.bilibili\.com/(\d+)/favlist\?fid=opus'
		example:     'https://space.bilibili.com/12345/favlist?fid=opus'
		new:         extractor.unported
	},
]
