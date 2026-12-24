// Copyright 2022-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://itaku.ee/
module itaku

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?itaku\.ee'

// site is what the classes have in common.
const site = Class{
	category:         'itaku'
	directory_fmt:    ['{category}', '{owner_username}']
	filename_fmt:     '{id}{title:? //}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://itaku.ee'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'ItakuGalleryExtractor'
		subcategory: 'gallery'
		pattern:     base_pattern + r'/profile/([^/?#]+)/gallery(?:/(\d+))?'
		example:     'https://itaku.ee/profile/USER/gallery'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'ItakuPostsExtractor'
		subcategory:   'posts'
		directory_fmt: ['{category}', '{owner_username}', 'Posts', '{id}{title:? //}']
		filename_fmt:  '{file[id]}{file[title]:? //}.{extension}'
		archive_fmt:   '{id}_{file[id]}'
		pattern:       base_pattern + r'/profile/([^/?#]+)/posts(?:/(\d+))?'
		example:       'https://itaku.ee/profile/USER/posts'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ItakuStarsExtractor'
		subcategory: 'stars'
		pattern:     base_pattern + r'/profile/([^/?#]+)/stars(?:/(\d+))?'
		example:     'https://itaku.ee/profile/USER/stars'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ItakuFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/profile/([^/?#]+)/following'
		example:     'https://itaku.ee/profile/USER/following'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ItakuFollowersExtractor'
		subcategory: 'followers'
		pattern:     base_pattern + '/profile/([^/?#]+)/followers'
		example:     'https://itaku.ee/profile/USER/followers'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ItakuBookmarksExtractor'
		subcategory: 'bookmarks'
		pattern:     base_pattern + r'/profile/([^/?#]+)/bookmarks/(image|user)/(\d+)'
		example:     'https://itaku.ee/profile/USER/bookmarks/image/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ItakuUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + r'/profile/([^/?#]+)/?(?:$|\?|#)'
		example:     'https://itaku.ee/profile/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ItakuImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/images/(\d+)'
		example:     'https://itaku.ee/images/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'ItakuPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{owner_username}', 'Posts', '{id}{title:? //}']
		filename_fmt:  '{file[id]}{file[title]:? //}.{extension}'
		archive_fmt:   '{id}_{file[id]}'
		pattern:       base_pattern + r'/posts/(\d+)'
		example:       'https://itaku.ee/posts/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ItakuSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/home/images/?\?([^#]+)'
		example:     'https://itaku.ee/home/images?tags=SEARCH'
		new:         extractor.unported
	},
]
