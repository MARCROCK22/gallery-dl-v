// Copyright 2023-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.pornpics.com/
module pornpics

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?pornpics\.com(?:/\w\w)?'

// site is what the classes have in common.
const site = Class{
	category:         'pornpics'
	root:             'https://www.pornpics.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...extractor.gallery_class
		name:             'PornpicsGalleryExtractor'
		category:         'pornpics'
		root:             'https://www.pornpics.com'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'/galleries/((?:[^/?#]+-)?(\d+))'
		example:          'https://www.pornpics.com/galleries/TITLE-12345/'
		new:              extractor.unported
	},
	Class{
		...site
		name:        'PornpicsTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '/tags/([^/?#]+)'
		example:     'https://www.pornpics.com/tags/TAGS/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PornpicsSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/(?:\?q=|pornstars/|channels/)([^/&#]+)'
		example:     'https://www.pornpics.com/?q=QUERY'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PornpicsListingExtractor'
		subcategory: 'listing'
		pattern:     base_pattern + '/(popular|recent|rating|likes|views|comments)/?\$'
		example:     'https://www.pornpics.com/popular/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PornpicsCategoryExtractor'
		subcategory: 'category'
		pattern:     base_pattern + '/([^/?#]+)/?\$'
		example:     'https://www.pornpics.com/ass/'
		new:         extractor.unported
	},
]
