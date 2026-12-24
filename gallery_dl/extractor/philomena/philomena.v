// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Philomena sites
module philomena

import gallery_dl.extractor { Class, Instance }
import gallery_dl.value { dict, v }

const family = extractor.new_family('philomena', [
	Instance{
		category: 'derpibooru'
		root:     'https://derpibooru.org'
		pattern:  r'(?:www\.)?derpibooru\.org'
		info:     dict({
			'filter_id': v('56027')
		})
	},
	Instance{
		category: 'ponybooru'
		root:     'https://ponybooru.org'
		pattern:  r'(?:www\.)?ponybooru\.org'
		info:     dict({
			'filter_id': v('3')
		})
	},
	Instance{
		category: 'furbooru'
		root:     'https://furbooru.org'
		pattern:  r'furbooru\.org'
		info:     dict({
			'filter_id': v('2')
		})
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:     'philomena'
	archive_fmt:      '{id}'
	request_interval: '0.5-1.5'
	family:           family
}

pub const classes = [
	Class{
		...site
		name:        'PhilomenaPostExtractor'
		subcategory: 'post'
		pattern:     r'/(?:images/)?(\d+)'
		example:     'https://derpibooru.org/images/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'PhilomenaSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       r'/(?:search/?\?([^#]+)|tags/([^/?#]+))'
		example:       'https://derpibooru.org/search?q=QUERY'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PhilomenaGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', 'galleries', '{gallery[id]} {gallery[title]}']
		pattern:       r'/galleries/(\d+)'
		example:       'https://derpibooru.org/galleries/12345'
		new:           extractor.unported
	},
]
