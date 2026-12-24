// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imhentai.xxx/ and mirror sites
module imhentai

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('IMHentai', [
	Instance{
		category: 'imhentai'
		root:     'https://imhentai.xxx'
		pattern:  r'(?:www\.)?imhentai\.xxx'
	},
	Instance{
		category: 'hentaiera'
		root:     'https://hentaiera.com'
		pattern:  r'(?:www\.)?hentaiera\.com'
	},
	Instance{
		category: 'hentairox'
		root:     'https://hentairox.com'
		pattern:  r'(?:www\.)?hentairox\.com'
	},
	Instance{
		category: 'hentaifox'
		root:     'https://hentaifox.com'
		pattern:  r'(?:www\.)?hentaifox\.com'
	},
	Instance{
		category: 'hentaienvy'
		root:     'https://hentaienvy.com'
		pattern:  r'(?:www\.)?hentaienvy\.com'
	},
	Instance{
		category: 'hentaizap'
		root:     'https://hentaizap.com'
		pattern:  r'(?:www\.)?hentaizap\.com'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'IMHentai'
	family:       family
}

pub const classes = [
	Class{
		...extractor.gallery_class
		name:         'ImhentaiGalleryExtractor'
		basecategory: 'IMHentai'
		family:       family
		pattern:      r'/(?:gallery|view)/(\d+)'
		example:      'https://imhentai.xxx/gallery/12345/'
		new:          extractor.unported
	},
	Class{
		...site
		name:        'ImhentaiTagExtractor'
		subcategory: 'tag'
		pattern:     '(/(?:artist|category|character|group|language|parody|tag)/([^/?#]+))'
		example:     'https://imhentai.xxx/tag/TAG/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImhentaiSearchExtractor'
		subcategory: 'search'
		pattern:     r'(/(?:advanced-)?search/?\?[^#]+|/[^/?#]+/?)'
		example:     'https://imhentai.xxx/search/?key=QUERY'
		new:         extractor.unported
	},
]
