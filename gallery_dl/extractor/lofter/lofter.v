// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.lofter.com/
module lofter

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:      'lofter'
	directory_fmt: ['{category}', '{blog_name}']
	filename_fmt:  '{id}_{num}.{extension}'
	archive_fmt:   '{id}_{num}'
	root:          'https://www.lofter.com'
}

pub const classes = [
	Class{
		...site
		name:        'LofterPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?[\w-]+\.lofter\.com/post/([0-9a-f]+)_([0-9a-f]+)'
		example:     'https://BLOG.lofter.com/post/12345678_90abcdef'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'LofterBlogPostsExtractor'
		subcategory: 'blog-posts'
		pattern:     r'(?:https?://)?(?:www\.lofter\.com/front/blog/home-page/([\w-]+)|([\w-]+)\.lofter\.com)/?(?:$|\?|#)'
		example:     'https://BLOG.lofter.com/'
		new:         extractor.unported
	},
]
