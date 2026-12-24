// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://wallhaven.cc/
module wallhaven

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:         'wallhaven'
	filename_fmt:     '{category}_{id}_{resolution}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://wallhaven.cc'
	request_interval: '1.4'
}

pub const classes = [
	Class{
		...site
		name:          'WallhavenSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search[tags]}']
		archive_fmt:   's_{search[q]}_{id}'
		pattern:       r'(?:https?://)?wallhaven\.cc/search(?:/?\?([^#]+))?'
		example:       'https://wallhaven.cc/search?q=QUERY'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'WallhavenCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{username}', '{collection_id}']
		pattern:       r'(?:https?://)?wallhaven\.cc/user/([^/?#]+)/favorites/(\d+)'
		example:       'https://wallhaven.cc/user/USER/favorites/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'WallhavenUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     r'(?:https?://)?wallhaven\.cc/user/([^/?#]+)/?$'
		example:     'https://wallhaven.cc/user/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'WallhavenCollectionsExtractor'
		subcategory: 'collections'
		pattern:     r'(?:https?://)?wallhaven\.cc/user/([^/?#]+)/favorites/?$'
		example:     'https://wallhaven.cc/user/USER/favorites'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'WallhavenUploadsExtractor'
		subcategory:   'uploads'
		directory_fmt: ['{category}', '{username}']
		archive_fmt:   'u_{username}_{id}'
		pattern:       r'(?:https?://)?wallhaven\.cc/user/([^/?#]+)/uploads'
		example:       'https://wallhaven.cc/user/USER/uploads'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'WallhavenImageExtractor'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:wallhaven\.cc/w/|whvn\.cc/|w\.wallhaven\.cc/[a-z]+/\w\w/wallhaven-)(\w+)'
		example:     'https://wallhaven.cc/w/ID'
		new:         extractor.unported
	},
]
