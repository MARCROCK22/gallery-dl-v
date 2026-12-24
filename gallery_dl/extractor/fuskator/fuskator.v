// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fuskator.com/
module fuskator

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'fuskator'
	root:     'https://fuskator.com'
}

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'FuskatorGalleryExtractor'
		category: 'fuskator'
		root:     'https://fuskator.com'
		pattern:  r'(?:https?://)?fuskator\.com/(?:thumbs|expanded)/([^/?#]+)'
		example:  'https://fuskator.com/thumbs/ID/'
		new:      extractor.unported
	},
	Class{
		...site
		name:        'FuskatorSearchExtractor'
		subcategory: 'search'
		pattern:     r'(?:https?://)?fuskator\.com(/(?:search|page)/.+)'
		example:     'https://fuskator.com/search/TAG/'
		new:         extractor.unported
	},
]
