// Copyright 2023-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for szurubooru instances
module szurubooru

import gallery_dl.extractor { Class, Instance }
import gallery_dl.value { dict, v }

const family = extractor.new_family('szurubooru', [
	Instance{
		category: 'bcbnsfw'
		root:     'https://booru.bcbnsfw.space'
		pattern:  r'booru\.bcbnsfw\.space'
		info:     dict({
			'query-all': v('*')
		})
	},
	Instance{
		category: 'snootbooru'
		root:     'https://snootbooru.com'
		pattern:  r'snootbooru\.com'
	},
	Instance{
		category: 'visuabusters'
		root:     'https://www.visuabusters.com/booru'
		pattern:  r'(?:www\.)?visuabusters\.com/booru'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'szurubooru'
	filename_fmt: '{id}_{version}_{checksumMD5}.{extension}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'SzurubooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}_{version}'
		pattern:       '/posts(?:/query=([^/?#]*))?'
		example:       'https://booru.bcbnsfw.space/posts/query=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'SzurubooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}_{version}'
		pattern:     r'/post/(\d+)'
		example:     'https://booru.bcbnsfw.space/post/12345'
		new:         extractor.unported
	},
]
