// Copyright 2020-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Moebooru based sites
module moebooru

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('moebooru', [
	Instance{
		category: 'yandere'
		root:     'https://yande.re'
		pattern:  r'yande\.re'
	},
	Instance{
		category: 'konachan'
		root:     'https://konachan.com'
		pattern:  r'konachan\.(?:com|net)'
	},
	Instance{
		category: 'sakugabooru'
		root:     'https://www.sakugabooru.com'
		pattern:  r'(?:www\.)?sakugabooru\.com'
	},
	Instance{
		category: 'lolibooru'
		root:     'https://lolibooru.moe'
		pattern:  r'lolibooru\.moe'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'moebooru'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'MoebooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'/post\?(?:[^&#]*&)*tags=([^&#]*)'
		example:       'https://yande.re/post?tags=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'MoebooruPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       r'/pool/show/(\d+)'
		example:       'https://yande.re/pool/show/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'MoebooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     r'/post/show/(\d+)'
		example:     'https://yande.re/post/show/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'MoebooruPopularExtractor'
		subcategory:   'popular'
		directory_fmt: ['{category}', 'popular', '{scale}', '{date}']
		archive_fmt:   'P_{scale[0]}_{date}_{id}'
		pattern:       r'/post/popular_(by_(?:day|week|month)|recent)(?:\?([^#]*))?'
		example:       'https://yande.re/post/popular_by_month?year=YYYY&month=MM'
		new:           extractor.unported
	},
]
