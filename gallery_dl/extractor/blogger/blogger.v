// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Blogger blogs
module blogger

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('blogger', [
	Instance{
		category: 'blogspot'
		pattern:  r'[\w-]+\.blogspot\.com'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:  'blogger'
	directory_fmt: ['blogger', '{blog[name]}', '{post[date]:%Y-%m-%d} {post[title]}']
	filename_fmt:  '{num:>03}.{extension}'
	archive_fmt:   '{post[id]}_{num}'
	family:        family
}

pub const classes = [
	Class{
		...site
		name:        'BloggerPostExtractor'
		subcategory: 'post'
		pattern:     r'(/\d\d\d\d/\d\d/[^/?#]+\.html)'
		example:     'https://BLOG.blogspot.com/1970/01/TITLE.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BloggerBlogExtractor'
		subcategory: 'blog'
		pattern:     '/?\$'
		example:     'https://BLOG.blogspot.com/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BloggerSearchExtractor'
		subcategory: 'search'
		pattern:     r'/search/?\?q=([^&#]+)'
		example:     'https://BLOG.blogspot.com/search?q=QUERY'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BloggerLabelExtractor'
		subcategory: 'label'
		pattern:     '/search/label/([^/?#]+)'
		example:     'https://BLOG.blogspot.com/search/label/LABEL'
		new:         extractor.unported
	},
]
