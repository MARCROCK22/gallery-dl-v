// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.tiktok.com/
module tiktok

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?tiktokv?\.com'

// site is what the classes have in common.
const site = Class{
	category:       'tiktok'
	directory_fmt:  ['{category}', '{user}']
	filename_fmt:   '{id}{num:?_//>02} {title[b:150]}{file_id:? [/]/}.{extension}'
	archive_fmt:    '{id}_{num}_{file_id}'
	root:           'https://www.tiktok.com'
	cookies_domain: '.tiktok.com'
}

pub const classes = [
	Class{
		...site
		name:        'TiktokPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(?:@([\w_.-]*)|share)/(?:phot|vide)o/(\d+)'
		example:     'https://www.tiktok.com/@USER/photo/1234567890'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TiktokVmpostExtractor'
		subcategory: 'vmpost'
		pattern:     r'(?:https?://)?(?:(?:v[mt]\.)?tiktok\.com|(?:www\.)?tiktok\.com/t)/(?!@)([^/?#]+)'
		example:     'https://vm.tiktok.com/1a2B3c4E5'
		new:         extractor.unported
	},
	Class{
		...site
		name:           'TiktokUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + r'/@([\w_.-]+)/?(?:$|\?|#)'
		example:        'https://www.tiktok.com/@USER'
		new:            extractor.unported
	},
	Class{
		...site
		name:        'TiktokAvatarExtractor'
		subcategory: 'avatar'
		pattern:     base_pattern + r'/@([\w_.-]+)/avatar'
		example:     'https://www.tiktok.com/@USER/avatar'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TiktokPostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + r'/@([\w_.-]+)/posts'
		example:     'https://www.tiktok.com/@USER/posts'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TiktokRepostsExtractor'
		subcategory: 'reposts'
		pattern:     base_pattern + r'/@([\w_.-]+)/reposts'
		example:     'https://www.tiktok.com/@USER/reposts'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TiktokStoriesExtractor'
		subcategory: 'stories'
		pattern:     base_pattern + r'/@([\w_.-]+)/stories'
		example:     'https://www.tiktok.com/@USER/stories'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TiktokLikesExtractor'
		subcategory: 'likes'
		pattern:     base_pattern + r'/@([\w_.-]+)/like[sd]'
		example:     'https://www.tiktok.com/@USER/liked'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TiktokSavedExtractor'
		subcategory: 'saved'
		pattern:     base_pattern + r'/@([\w_.-]+)/saved'
		example:     'https://www.tiktok.com/@USER/saved'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TiktokFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/following'
		example:     'https://www.tiktok.com/following'
		new:         extractor.unported
	},
]
