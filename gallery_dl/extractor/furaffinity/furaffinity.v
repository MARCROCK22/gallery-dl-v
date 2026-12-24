// Copyright 2020-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.furaffinity.net/
module furaffinity

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.|sfw\.)?(?:f[ux]|f?xfu)raffinity\.net'

// site is what the classes have in common.
const site = Class{
	category:         'furaffinity'
	directory_fmt:    ['{category}', '{user!l}']
	filename_fmt:     '{id}{title:? //}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://www.furaffinity.net'
	cookies_domain:   '.furaffinity.net'
	request_interval: '1.0'
}

pub const classes = [
	Class{
		...site
		name:        'FuraffinityGalleryExtractor'
		subcategory: 'gallery'
		pattern:     base_pattern + '/gallery/([^/?#]+)(?:\$|/(?!folder/))'
		example:     'https://www.furaffinity.net/gallery/USER/'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'FuraffinityFolderExtractor'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{user!l}', 'Folders', '{folder_id}{folder_name:? //}']
		pattern:       base_pattern + r'/gallery/([^/?#]+)/folder/(\d+)(?:/([^/?#]+))?'
		example:       'https://www.furaffinity.net/gallery/USER/folder/12345/FOLDER'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'FuraffinityScrapsExtractor'
		subcategory:   'scraps'
		directory_fmt: ['{category}', '{user!l}', 'Scraps']
		pattern:       base_pattern + '/scraps/([^/?#]+)'
		example:       'https://www.furaffinity.net/scraps/USER/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'FuraffinityFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{user!l}', 'Favorites']
		pattern:       base_pattern + r'/favorites/([^/?#]+)(/\d+/(?:next|prev))?'
		example:       'https://www.furaffinity.net/favorites/USER/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'FuraffinitySearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search}']
		pattern:       base_pattern + '/search(?:/([^/?#]+))?/?[?&]([^#]+)'
		example:       'https://www.furaffinity.net/search/?q=QUERY'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'FuraffinityPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(?:view|full)/(\d+)'
		example:     'https://www.furaffinity.net/view/12345/'
		new:         extractor.unported
	},
	Class{
		...site
		name:           'FuraffinityUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + '/user/([^/?#]+)'
		example:        'https://www.furaffinity.net/user/USER/'
		new:            extractor.unported
	},
	Class{
		...site
		name:        'FuraffinityFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/watchlist/by/([^/?#]+)'
		example:     'https://www.furaffinity.net/watchlist/by/USER/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FuraffinitySubmissionsExtractor'
		subcategory: 'submissions'
		pattern:     base_pattern + '(/msg/submissions(?:/[^/?#]+)?)'
		example:     'https://www.furaffinity.net/msg/submissions'
		new:         extractor.unported
	},
]
