// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://e621.net/ and other e621 instances
module e621

import gallery_dl.extractor { Class, Instance }
import gallery_dl.util

const family = extractor.new_family('E621', [
	Instance{
		category: 'e621'
		root:     'https://e621.net'
		pattern:  r'e621\.(?:net|cc)'
	},
	Instance{
		category: 'e926'
		root:     'https://e926.net'
		pattern:  r'e926\.net'
	},
	Instance{
		category: 'e6ai'
		root:     'https://e6ai.net'
		pattern:  r'e6ai\.net'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:         'E621'
	filename_fmt:         '{category}_{id}_{filename}.{extension}'
	useragent:            util.useragent_gallerydl + ' (by mikf)'
	request_interval:     '0.5-1.5'
	request_interval_min: 1.0
	family:               family
}

pub const classes = [
	Class{
		...site
		name:          'E621TagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'/posts?(?:\?[^#]*?tags=|/index/\d+/)([^&#]*)'
		example:       'https://e621.net/posts?tags=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'E621PoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool[id]} {pool[name]}']
		filename_fmt:  '{num:>04}_{id}_{filename}.{extension}'
		archive_fmt:   'p_{pool[id]}_{id}'
		pattern:       r'/pool(?:s|/show)/(\d+)'
		example:       'https://e621.net/pools/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'E621PostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     r'/p(?:ost(?:s|/show)/(\d+)|/(\w+))'
		example:     'https://e621.net/posts/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'E621PopularExtractor'
		subcategory:   'popular'
		directory_fmt: ['{category}', 'popular', '{scale}', '{date}']
		archive_fmt:   'P_{scale[0]}_{date}_{id}'
		pattern:       r'/explore/posts/popular(?:\?([^#]*))?'
		example:       'https://e621.net/explore/posts/popular'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'E621ArtistExtractor'
		subcategory: 'artist'
		pattern:     r'/artists/(\d+)'
		example:     'https://e621.net/artists/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'E621ArtistSearchExtractor'
		subcategory: 'artist-search'
		pattern:     r'/artists/?\?([^#]+)'
		example:     'https://e621.net/artists?QUERY'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'E621FavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'Favorites', '{user_id}']
		archive_fmt:   'f_{user_id}_{id}'
		pattern:       r'/favorites(?:\?([^#]*))?'
		example:       'https://e621.net/favorites'
		new:           extractor.unported
	},
	Class{
		name:         'E621FrontendExtractor'
		category:     'e621'
		subcategory:  'frontend'
		basecategory: 'E621'
		pattern:      r'(?:https?://)?e621\.(?:cc/\?tags|anthro\.fr/\?q)=([^&#]*)'
		example:      'https://e621.cc/?tags=TAG'
		new:          extractor.unported
	},
]
