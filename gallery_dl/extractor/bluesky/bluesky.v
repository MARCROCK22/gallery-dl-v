// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://bsky.app/
module bluesky

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:(?:www\.)?(?:c|[fv]x)?bs[ky]y[ex]?\.app|main\.bsky\.dev)'

// site is what the classes have in common.
const site = Class{
	category:      'bluesky'
	directory_fmt: ['{category}', '{author[handle]}']
	filename_fmt:  '{createdAt[:19]}_{post_id}_{num}.{extension}'
	archive_fmt:   '{filename}'
	root:          'https://bsky.app'
}

pub const classes = [
	Class{
		...site
		name:        'BlueskyUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + '/profile/([^/?#]+)\$'
		example:     'https://bsky.app/profile/HANDLE'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BlueskyPostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + '/profile/([^/?#]+)/posts'
		example:     'https://bsky.app/profile/HANDLE/posts'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BlueskyRepliesExtractor'
		subcategory: 'replies'
		pattern:     base_pattern + '/profile/([^/?#]+)/replies'
		example:     'https://bsky.app/profile/HANDLE/replies'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BlueskyMediaExtractor'
		subcategory: 'media'
		pattern:     base_pattern + '/profile/([^/?#]+)/media'
		example:     'https://bsky.app/profile/HANDLE/media'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BlueskyVideoExtractor'
		subcategory: 'video'
		pattern:     base_pattern + '/profile/([^/?#]+)/video'
		example:     'https://bsky.app/profile/HANDLE/video'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BlueskyLikesExtractor'
		subcategory: 'likes'
		pattern:     base_pattern + '/profile/([^/?#]+)/likes'
		example:     'https://bsky.app/profile/HANDLE/likes'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BlueskyFeedExtractor'
		subcategory: 'feed'
		pattern:     base_pattern + '/profile/([^/?#]+)/feed/([^/?#]+)'
		example:     'https://bsky.app/profile/HANDLE/feed/NAME'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BlueskyListExtractor'
		subcategory: 'list'
		pattern:     base_pattern + '/profile/([^/?#]+)/lists/([^/?#]+)'
		example:     'https://bsky.app/profile/HANDLE/lists/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BlueskyFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/profile/([^/?#]+)/follows'
		example:     'https://bsky.app/profile/HANDLE/follows'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BlueskyPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/profile/([^/?#]+)/post/([^/?#]+)'
		example:     'https://bsky.app/profile/HANDLE/post/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BlueskyInfoExtractor'
		subcategory: 'info'
		pattern:     base_pattern + '/profile/([^/?#]+)/info'
		example:     'https://bsky.app/profile/HANDLE/info'
		new:         extractor.unported
	},
	Class{
		...site
		name:         'BlueskyAvatarExtractor'
		subcategory:  'avatar'
		filename_fmt: 'avatar_{post_id}.{extension}'
		pattern:      base_pattern + '/profile/([^/?#]+)/avatar'
		example:      'https://bsky.app/profile/HANDLE/avatar'
		new:          extractor.unported
	},
	Class{
		...site
		name:         'BlueskyBackgroundExtractor'
		subcategory:  'background'
		filename_fmt: 'background_{post_id}.{extension}'
		pattern:      base_pattern + '/profile/([^/?#]+)/ba(?:nner|ckground)'
		example:      'https://bsky.app/profile/HANDLE/banner'
		new:          extractor.unported
	},
	Class{
		...site
		name:        'BlueskySearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search(?:/|\?q=)(.+)'
		example:     'https://bsky.app/search?q=QUERY'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BlueskyHashtagExtractor'
		subcategory: 'hashtag'
		pattern:     base_pattern + '/hashtag/([^/?#]+)(?:/(top|latest))?'
		example:     'https://bsky.app/hashtag/NAME'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BlueskyBookmarkExtractor'
		subcategory: 'bookmark'
		pattern:     base_pattern + '/saved'
		example:     'https://bsky.app/saved'
		new:         extractor.unported
	},
]
