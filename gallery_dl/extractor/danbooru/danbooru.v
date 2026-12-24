// Copyright 2014-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://danbooru.donmai.us/ and other Danbooru instances
module danbooru

import gallery_dl.extractor { Class, Instance }
import gallery_dl.util

const family = extractor.new_family('Danbooru', [
	Instance{
		category: 'danbooru'
		pattern:  r'(?:(?:danbooru|hijiribe|sonohara|safebooru)\.donmai\.us|donmai\.moe)'
	},
	Instance{
		category: 'atfbooru'
		root:     'https://booru.allthefallen.moe'
		pattern:  r'booru\.allthefallen\.moe'
	},
	Instance{
		category: 'aibooru'
		pattern:  r'(?:safe\.|general\.)?aibooru\.(?:online|download)'
	},
	Instance{
		category: 'booruvar'
		root:     'https://booru.borvar.art'
		pattern:  r'booru\.borvar\.art'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:     'Danbooru'
	filename_fmt:     '{category}_{id}_{filename}.{extension}'
	useragent:        util.useragent_gallerydl
	request_interval: '0.5-1.5'
	family:           family
}

pub const classes = [
	Class{
		...site
		name:          'DanbooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'/posts\?(?:[^&#]*&)*tags=([^&#]*)'
		example:       'https://danbooru.donmai.us/posts?tags=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'DanbooruRandomExtractor'
		subcategory:   'random'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'/posts/random(?:\?(?:[^&#]*&)*tags=([^&#]*))?'
		example:       'https://danbooru.donmai.us/posts/random?tags=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'DanbooruPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool[id]} {pool[name]}']
		filename_fmt:  '{num:>04}_{id}_{filename}.{extension}'
		archive_fmt:   'p_{pool[id]}_{id}'
		pattern:       r'/pool(?:s|/show)/(\d+)'
		example:       'https://danbooru.donmai.us/pools/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'DanbooruFavgroupExtractor'
		subcategory:   'favgroup'
		directory_fmt: ['{category}', 'Favorite Groups', '{favgroup[id]} {favgroup[name]}']
		filename_fmt:  '{num:>04}_{id}_{filename}.{extension}'
		archive_fmt:   'fg_{favgroup[id]}_{id}'
		pattern:       r'/favorite_group(?:s|/show)/(\d+)'
		example:       'https://danbooru.donmai.us/favorite_groups/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'DanbooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     r'/post(?:s|/show)/(\d+)'
		example:     'https://danbooru.donmai.us/posts/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:         'DanbooruMediaassetExtractor'
		subcategory:  'media-asset'
		filename_fmt: '{category}_ma{id}_{filename}.{extension}'
		archive_fmt:  'm{id}'
		pattern:      r'/media_assets/(\d+)'
		example:      'https://danbooru.donmai.us/media_assets/12345'
		new:          extractor.unported
	},
	Class{
		...site
		name:          'DanbooruPopularExtractor'
		subcategory:   'popular'
		directory_fmt: ['{category}', 'popular', '{scale}', '{date}']
		archive_fmt:   'P_{scale[0]}_{date}_{id}'
		pattern:       r'/(?:explore/posts/)?popular(?:\?([^#]*))?'
		example:       'https://danbooru.donmai.us/explore/posts/popular'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'DanbooruArtistExtractor'
		subcategory: 'artist'
		pattern:     r'/artists/(\d+)'
		example:     'https://danbooru.donmai.us/artists/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'DanbooruArtistSearchExtractor'
		subcategory: 'artist-search'
		pattern:     r'/artists/?\?([^#]+)'
		example:     'https://danbooru.donmai.us/artists?QUERY'
		new:         extractor.unported
	},
]
