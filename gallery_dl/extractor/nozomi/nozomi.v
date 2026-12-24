// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://nozomi.la/
module nozomi

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:     'nozomi'
	filename_fmt: '{postid} {dataid}.{extension}'
	root:         'https://nozomi.la'
}

pub const classes = [
	Class{
		...site
		name:        'NozomiPostExtractor'
		subcategory: 'post'
		archive_fmt: '{dataid}'
		pattern:     r'(?:https?://)?nozomi\.la/post/(\d+)'
		example:     'https://nozomi.la/post/12345.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NozomiIndexExtractor'
		subcategory: 'index'
		archive_fmt: '{dataid}'
		pattern:     r'(?:https?://)?nozomi\.la/(?:(index(?:-Popular)?)-(\d+)\.html)?(?:$|#|\?)'
		example:     'https://nozomi.la/index-1.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'NozomiTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{dataid}'
		pattern:       r'(?:https?://)?nozomi\.la/tag/([^/?#]+)-(\d+)\.'
		example:       'https://nozomi.la/tag/TAG-1.html'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'NozomiSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags:J }']
		archive_fmt:   't_{search_tags}_{dataid}'
		pattern:       r'(?:https?://)?nozomi\.la/search\.html\?q=([^&#]+)'
		example:       'https://nozomi.la/search.html?q=QUERY'
		new:           extractor.unported
	},
]
