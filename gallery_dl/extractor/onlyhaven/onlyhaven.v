// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cum.st/
module onlyhaven

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?cum\.st'

// site is what the classes have in common.
const site = Class{
	category:       'onlyhaven'
	directory_fmt:  ['{category}', '{service}', '{user}']
	filename_fmt:   '{id}_{title!W:X64/.../}_{num:>02}_{filename[:180]}.{extension}'
	archive_fmt:    '{service}_{user}_{id}_{num}'
	root:           'https://cum.st'
	cookies_domain: '.cum.st'
}

pub const classes = [
	Class{
		...site
		name:           'OnlyhavenUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + r'/creators/([^/?#]+)/([^/?#]+)/?(?:\?(?!tab=)([^#]+))?(?:$|#)'
		example:        'https://cum.st/creators/SERVICE/12345'
		new:            extractor.unported
	},
	Class{
		...site
		name:        'OnlyhavenUserPostsExtractor'
		subcategory: 'user-posts'
		pattern:     base_pattern + r'/creators/([^/?#]+)/([^/?#]+)/?\?tab=posts(?:&([^#]+))?'
		example:     'https://cum.st/creators/SERVICE/12345?tab=posts'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'OnlyhavenUserDmsExtractor'
		subcategory: 'user-dms'
		pattern:     base_pattern + r'/creators/([^/?#]+)/([^/?#]+)/?\?tab=dms(?:&([^#]+))?'
		example:     'https://cum.st/creators/SERVICE/12345?tab=dms'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'OnlyhavenPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/creators/([^/?#]+)/([^/?#]+)/post/([^/?#]+)'
		example:     'https://cum.st/creators/SERVICE/12345/post/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'OnlyhavenDmExtractor'
		subcategory: 'dm'
		pattern:     base_pattern + '/creators/([^/?#]+)/([^/?#]+)/dm/([^/?#]+)'
		example:     'https://cum.st/creators/SERVICE/12345/dm/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'OnlyhavenPostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + r'/(posts)(?:/?\?([^#]+))?'
		example:     'https://cum.st/posts'
		new:         extractor.unported
	},
]
