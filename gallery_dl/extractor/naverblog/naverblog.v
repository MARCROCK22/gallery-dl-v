// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://blog.naver.com/
module naverblog

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'naver-blog'
	root:     'https://blog.naver.com'
}

pub const classes = [
	Class{
		...site
		name:          'NaverBlogPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{blog[user]} {blog[id]}', '{post[date]:%Y-%m-%d} {post[title]}']
		filename_fmt:  '{num:>03}.{extension}'
		archive_fmt:   '{blog[id]}_{post[num]}_{num}'
		pattern:       r'(?:https?://)?blog\.naver\.com/(?:PostView\.n(?:aver|hn)\?blogId=(\w+)&logNo=(\d+)|(\w+)/(\d+)/?$)'
		example:       'https://blog.naver.com/BLOGID/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:             'NaverBlogBlogExtractor'
		subcategory:      'blog'
		categorytransfer: true
		pattern:          r'(?:https?://)?blog\.naver\.com/(?:PostList\.n(?:aver|hn)\?(?:[^&#]+&)*blogId=([^&#]+)|(\w+)/?$)'
		example:          'https://blog.naver.com/BLOGID'
		new:              extractor.unported
	},
]
