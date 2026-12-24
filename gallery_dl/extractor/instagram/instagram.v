// Copyright 2018-2020 Leonardo Taccari
// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.instagram.com/
module instagram

import gallery_dl.extractor { Class }
import gallery_dl.util

const base_pattern = r'(?:https?://)?(?:www\.)?instagram\.com'

// site is what the classes have in common.
const site = Class{
	category:         'instagram'
	directory_fmt:    ['{category}', '{username}']
	filename_fmt:     '{sidecar_media_id:?/_/}{media_id}.{extension}'
	archive_fmt:      '{media_id}'
	root:             'https://www.instagram.com'
	cookies_domain:   '.instagram.com'
	useragent:        util.useragent_chrome
	request_interval: '6.0-12.0'
}

pub const classes = [
	Class{
		...site
		name:        'InstagramPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/(?:share()(?:/(?:p|tv|reels?()))?|(?:[^/?#]+/)?(?:p|tv|reels?()))/([^/?#]+)'
		example:     'https://www.instagram.com/p/abcdefg/'
		new:         extractor.unported
	},
	Class{
		...site
		name:           'InstagramUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/?(?:\$|[?#])'
		example:        'https://www.instagram.com/USER/'
		new:            extractor.unported
	},
	Class{
		...site
		name:        'InstagramPostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/posts'
		example:     'https://www.instagram.com/USER/posts/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramReelsExtractor'
		subcategory: 'reels'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/reels'
		example:     'https://www.instagram.com/USER/reels/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramTaggedExtractor'
		subcategory: 'tagged'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/tagged'
		example:     'https://www.instagram.com/USER/tagged/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramGuideExtractor'
		subcategory: 'guide'
		pattern:     base_pattern + r'/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/guide/[^/?#]+/(\d+)'
		example:     'https://www.instagram.com/USER/guide/NAME/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramSavedExtractor'
		subcategory: 'saved'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/saved(?:/all-posts)?/?\$'
		example:     'https://www.instagram.com/USER/saved/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramCollectionExtractor'
		subcategory: 'collection'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/saved/([^/?#]+)/([^/?#]+)'
		example:     'https://www.instagram.com/USER/saved/COLLECTION/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramStoriesTrayExtractor'
		subcategory: 'stories-tray'
		pattern:     base_pattern + '/stories/me/?\$()'
		example:     'https://www.instagram.com/stories/me/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramStoriesExtractor'
		subcategory: 'stories'
		pattern:     base_pattern + r'/s(?:tories/(?:highlights/(\d+)|([^/?#]+)(?:/(\d+))?)|/(aGlnaGxpZ2h0[^?#]+)(?:\?story_media_id=(\d+))?)'
		example:     'https://www.instagram.com/stories/USER/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramHighlightsExtractor'
		subcategory: 'highlights'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/highlights'
		example:     'https://www.instagram.com/USER/highlights/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramFollowersExtractor'
		subcategory: 'followers'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/followers'
		example:     'https://www.instagram.com/USER/followers/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/following'
		example:     'https://www.instagram.com/USER/following/'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'InstagramTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{subcategory}', '{tag}']
		pattern:       base_pattern + '/explore/tags/([^/?#]+)'
		example:       'https://www.instagram.com/explore/tags/TAG/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'InstagramInfoExtractor'
		subcategory: 'info'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/info'
		example:     'https://www.instagram.com/USER/info/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramAvatarExtractor'
		subcategory: 'avatar'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/avatar'
		example:     'https://www.instagram.com/USER/avatar/'
		new:         extractor.unported
	},
]
