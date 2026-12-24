// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Gelbooru Beta 0.2 sites
module gelbooru_v02

import gallery_dl.extractor { Class, Instance }
import gallery_dl.value { dict, v }

const family = extractor.new_family('gelbooru_v02', [
	Instance{
		category: 'rule34'
		root:     'https://rule34.xxx'
		pattern:  r'(?:www\.)?rule34\.xxx'
		info:     dict({
			'root-api':         v('https://api.rule34.xxx')
			'request-interval': v(1.0)
		})
	},
	Instance{
		category: 'safebooru'
		root:     'https://safebooru.org'
		pattern:  r'safebooru\.org'
	},
	Instance{
		category: 'tbib'
		root:     'https://tbib.org'
		pattern:  r'tbib\.org'
	},
	Instance{
		category: 'hypnohub'
		root:     'https://hypnohub.net'
		pattern:  r'hypnohub\.net'
	},
	Instance{
		category: 'xbooru'
		root:     'https://xbooru.com'
		pattern:  r'xbooru\.com'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'gelbooru_v02'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'GelbooruV02TagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'/index\.php\?page=post&s=list&tags=([^&#]*)'
		example:       'https://safebooru.org/index.php?page=post&s=list&tags=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'GelbooruV02PoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       r'/index\.php\?page=pool&s=show&id=(\d+)'
		example:       'https://safebooru.org/index.php?page=pool&s=show&id=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'GelbooruV02FavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'favorites', '{favorite_id}']
		archive_fmt:   'f_{favorite_id}_{id}'
		pattern:       r'/index\.php\?page=favorites&s=view&id=(\d+)'
		example:       'https://safebooru.org/index.php?page=favorites&s=view&id=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'GelbooruV02PostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     r'/index\.php\?page=post&s=view&id=(\d+)'
		example:     'https://safebooru.org/index.php?page=post&s=view&id=12345'
		new:         extractor.unported
	},
]
