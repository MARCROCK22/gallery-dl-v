// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://x.com/
module twitter

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.|mobile\.)?(?:(?:[fv]x)?twitter|(?:fix(?:up|v))?x)\.com'

// site is what the classes have in common.
const site = Class{
	category:       'twitter'
	directory_fmt:  ['{category}', '{user[name]}']
	filename_fmt:   '{tweet_id}_{num}.{extension}'
	archive_fmt:    '{tweet_id}_{retweet_id}_{num}'
	root:           'https://x.com'
	cookies_domain: '.x.com'
	browser:        'firefox'
}

pub const classes = [
	Class{
		...site
		name:        'TwitterHomeExtractor'
		subcategory: 'home'
		pattern:     base_pattern + '/home(?:/fo(?:llowing|r[-_ ]?you()))?/?\$'
		example:     'https://x.com/home'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterNotificationsExtractor'
		subcategory: 'notifications'
		pattern:     base_pattern + '/(?:notifications|i/timeline())'
		example:     'https://x.com/notifications'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search/?\?(?:[^&#]+&)*q=([^&#]+)'
		example:     'https://x.com/search?q=QUERY'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterHashtagExtractor'
		subcategory: 'hashtag'
		pattern:     base_pattern + '/hashtag/([^/?#]+)'
		example:     'https://x.com/hashtag/NAME'
		new:         extractor.unported
	},
	Class{
		...site
		name:           'TwitterUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + r'/(?:([^/?#]+)/?(?:$|\?|#)|i(?:/user/|ntent/user\?user_id=)(\d+))'
		example:        'https://x.com/USER'
		new:            extractor.unported
	},
	Class{
		...site
		name:        'TwitterTimelineExtractor'
		subcategory: 'timeline'
		pattern:     base_pattern + r'/([^/?#]+)/timeline(?!\w)'
		example:     'https://x.com/USER/timeline'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterTweetsExtractor'
		subcategory: 'tweets'
		pattern:     base_pattern + r'/([^/?#]+)/tweets(?!\w)'
		example:     'https://x.com/USER/tweets'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterWithRepliesExtractor'
		subcategory: 'with-replies'
		pattern:     base_pattern + r'/([^/?#]+)/with_replies(?!\w)'
		example:     'https://x.com/USER/with_replies'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterHighlightsExtractor'
		subcategory: 'highlights'
		pattern:     base_pattern + r'/([^/?#]+)/highlights(?!\w)'
		example:     'https://x.com/USER/highlights'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterMediaExtractor'
		subcategory: 'media'
		pattern:     base_pattern + r'/([^/?#]+)/media(?!\w)'
		example:     'https://x.com/USER/media'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterLikesExtractor'
		subcategory: 'likes'
		pattern:     base_pattern + r'/([^/?#]+)/likes(?!\w)'
		example:     'https://x.com/USER/likes'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterBookmarkExtractor'
		subcategory: 'bookmark'
		pattern:     base_pattern + '/i/bookmarks()'
		example:     'https://x.com/i/bookmarks'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterListExtractor'
		subcategory: 'list'
		pattern:     base_pattern + r'/i/lists/(\d+)/?$'
		example:     'https://x.com/i/lists/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterListMembersExtractor'
		subcategory: 'list-members'
		pattern:     base_pattern + r'/i/lists/(\d+)/members'
		example:     'https://x.com/i/lists/12345/members'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + r'/([^/?#]+)/following(?!\w)'
		example:     'https://x.com/USER/following'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterFollowersExtractor'
		subcategory: 'followers'
		pattern:     base_pattern + r'/([^/?#]+)/followers(?!\w)'
		example:     'https://x.com/USER/followers'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'TwitterCommunityExtractor'
		subcategory:   'community'
		directory_fmt: ['{category}', 'Communities', '{community[name]} ({community[id]})']
		archive_fmt:   'C_{community[id]}_{tweet_id}_{num}'
		pattern:       base_pattern + r'/i/communities/(\d+)'
		example:       'https://x.com/i/communities/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'TwitterCommunitiesExtractor'
		subcategory:   'communities'
		directory_fmt: ['{category}', 'Communities', '{community[name]} ({community[id]})']
		archive_fmt:   'C_{community[id]}_{tweet_id}_{num}'
		pattern:       base_pattern + '/([^/?#]+)/communities/?\$'
		example:       'https://x.com/i/communities'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'TwitterEventExtractor'
		subcategory:   'event'
		directory_fmt: ['{category}', 'Events', '{event[id]} {event[short_title]}']
		pattern:       base_pattern + r'/i/events/(\d+)'
		example:       'https://x.com/i/events/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'TwitterTweetExtractor'
		subcategory: 'tweet'
		pattern:     base_pattern + r'/([^/?#]+|i/web)/status/(\d+)/?(?:$|\?|#|photo/|video/)'
		example:     'https://x.com/USER/status/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TwitterQuotesExtractor'
		subcategory: 'quotes'
		pattern:     base_pattern + r'/(?:[^/?#]+|i/web)/status/(\d+)/quotes'
		example:     'https://x.com/USER/status/12345/quotes'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'TwitterInfoExtractor'
		subcategory:   'info'
		directory_fmt: ['{category}', '{name}']
		pattern:       base_pattern + '/([^/?#]+)/info'
		example:       'https://x.com/USER/info'
		new:           extractor.unported
	},
	Class{
		...site
		name:         'TwitterAvatarExtractor'
		subcategory:  'avatar'
		filename_fmt: 'avatar {date}.{extension}'
		archive_fmt:  'AV_{user[id]}_{date}'
		pattern:      base_pattern + '/([^/?#]+)/photo'
		example:      'https://x.com/USER/photo'
		new:          extractor.unported
	},
	Class{
		...site
		name:         'TwitterBackgroundExtractor'
		subcategory:  'background'
		filename_fmt: 'background {date}.{extension}'
		archive_fmt:  'BG_{user[id]}_{date}'
		pattern:      base_pattern + '/([^/?#]+)/header_photo'
		example:      'https://x.com/USER/header_photo'
		new:          extractor.unported
	},
	Class{
		name:        'TwitterImageExtractor'
		category:    'twitter'
		subcategory: 'image'
		pattern:     r'https?://pbs\.twimg\.com/media/([\w-]+)(?:\?format=|\.)(\w+)'
		example:     'https://pbs.twimg.com/media/ABCDE?format=jpg&name=orig'
		new:         extractor.unported
	},
]
