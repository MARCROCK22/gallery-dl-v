// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for http://blog.livedoor.jp/
module livedoor

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:      'livedoor'
	directory_fmt: ['{category}', '{post[user]}']
	filename_fmt:  '{post[id]}_{post[title]}_{num:>02}.{extension}'
	archive_fmt:   '{post[id]}_{hash}'
	root:          'http://blog.livedoor.jp'
}

pub const classes = [
	Class{
		...site
		name:        'LivedoorBlogExtractor'
		subcategory: 'blog'
		pattern:     r'(?:https?://)?blog\.livedoor\.jp/(\w+)/?(?:$|[?#])'
		example:     'http://blog.livedoor.jp/USER/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'LivedoorPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?blog\.livedoor\.jp/(\w+)/archives/(\d+)'
		example:     'http://blog.livedoor.jp/USER/archives/12345.html'
		new:         extractor.unported
	},
]
