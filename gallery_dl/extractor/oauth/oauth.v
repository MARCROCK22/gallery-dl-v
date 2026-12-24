// Copyright 2017-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Utility classes to setup OAuth and link accounts to gallery-dl
module oauth

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'oauth'
}

pub const classes = [
	Class{
		...site
		name:        'OAuthFlickr'
		subcategory: 'flickr'
		pattern:     'oauth:flickr\$'
		example:     'oauth:flickr'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'OAuthSmugmug'
		subcategory: 'smugmug'
		pattern:     'oauth:smugmug\$'
		example:     'oauth:smugmug'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'OAuthTumblr'
		subcategory: 'tumblr'
		pattern:     'oauth:tumblr\$'
		example:     'oauth:tumblr'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'OAuthDeviantart'
		subcategory: 'deviantart'
		pattern:     'oauth:deviantart\$'
		example:     'oauth:deviantart'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'OAuthReddit'
		subcategory: 'reddit'
		pattern:     'oauth:reddit\$'
		example:     'oauth:reddit'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'OAuthMastodon'
		subcategory: 'mastodon'
		pattern:     'oauth:mastodon:(?:https?://)?([^/?#]+)'
		example:     'oauth:mastodon:mastodon.social'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'OAuthPixiv'
		subcategory: 'pixiv'
		pattern:     'oauth:pixiv\$'
		example:     'oauth:pixiv'
		new:         extractor.unported
	},
]
