// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.tumblr.com/
module tumblr

import gallery_dl.extractor { Class }

const base_pattern = r'(?:tumblr:(?:https?://)?([^/]+)|(?:https?://)?(?:(?:www\.)?tumblr\.com/(?:blog/(?:view/)?)?([\w-]+)|([\w-]+\.tumblr\.com)))'

// site is what the classes have in common.
const site = Class{
	category:      'tumblr'
	directory_fmt: ['{category}', '{blog_name}']
	filename_fmt:  '{category}_{blog_name}_{id}_{num:>02}.{extension}'
	archive_fmt:   '{id}_{num}'
}

pub const classes = [
	Class{
		...site
		name:        'TumblrUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'(?:/page/\d+|/archive)?/?$'
		example:     'https://www.tumblr.com/BLOG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TumblrPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(?:post/|image/)?(\d+)'
		example:     'https://www.tumblr.com/BLOG/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TumblrTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '(?:/archive)?/tagged/([^/?#]+)'
		example:     'https://www.tumblr.com/BLOG/tagged/TAG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TumblrDayExtractor'
		subcategory: 'day'
		pattern:     base_pattern + r'/day/(\d\d\d\d/\d\d/\d\d)'
		example:     'https://www.tumblr.com/BLOG/day/1970/01/01'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'TumblrLikesExtractor'
		subcategory:   'likes'
		directory_fmt: ['{category}', '{blog_name}', 'likes']
		archive_fmt:   'f_{blog[name]}_{id}_{num}'
		pattern:       base_pattern + '/likes'
		example:       'https://www.tumblr.com/BLOG/likes'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'TumblrFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/following'
		example:     'https://www.tumblr.com/BLOG/following'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TumblrFollowersExtractor'
		subcategory: 'followers'
		pattern:     base_pattern + '/followers'
		example:     'https://www.tumblr.com/BLOG/followers'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TumblrSearchExtractor'
		subcategory: 'search'
		pattern:     r'(?:https?://)?(?:www\.)?tumblr\.com/search/([^/?#]+)(?:/([^/?#]+)(?:/([^/?#]+))?)?(?:/?\?([^#]+))?'
		example:     'https://www.tumblr.com/search/QUERY'
		new:         extractor.unported
	},
]
