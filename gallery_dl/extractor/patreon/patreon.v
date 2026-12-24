// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.patreon.com/
module patreon

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:       'patreon'
	directory_fmt:  ['{category}', '{creator[full_name]}']
	filename_fmt:   '{id}_{title}_{num:>02}.{extension}'
	archive_fmt:    '{id}_{num}'
	root:           'https://www.patreon.com'
	cookies_domain: '.patreon.com'
	useragent:      'Patreon/126.9.0.15 (Android; Android 14; Scale/2.10)'
}

pub const classes = [
	Class{
		...site
		name:          'PatreonCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{creator[full_name]}', 'Collections',
			'{collection[title]} ({collection[id]})']
		pattern:       r'(?:https?://)?(?:www\.)?patreon\.com/collection/(\d+)'
		example:       'https://www.patreon.com/collection/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'PatreonCreatorExtractor'
		subcategory: 'creator'
		pattern:     r'(?:https?://)?(?:www\.)?patreon\.com/(?!(?:home|create|login|signup|search|posts|messages)(?:$|[/?#]))(?:profile/creators|(?:cw?/)?([^/?#]+)(?:/posts)?)/?(?:\?([^#]+))?'
		example:     'https://www.patreon.com/c/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PatreonUserExtractor'
		subcategory: 'user'
		pattern:     r'(?:https?://)?(?:www\.)?patreon\.com/home$'
		example:     'https://www.patreon.com/home'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PatreonPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?(?:www\.)?patreon\.com/posts/([^/?#]+)'
		example:     'https://www.patreon.com/posts/TITLE-12345'
		new:         extractor.unported
	},
]
