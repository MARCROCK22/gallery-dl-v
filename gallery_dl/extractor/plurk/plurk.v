// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.plurk.com/
module plurk

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:         'plurk'
	root:             'https://www.plurk.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'PlurkTimelineExtractor'
		subcategory: 'timeline'
		pattern:     r'(?:https?://)?(?:www\.)?plurk\.com/(?!p/)(\w+)/?(?:$|[?#])'
		example:     'https://www.plurk.com/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PlurkPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?(?:www\.)?plurk\.com/p/(\w+)'
		example:     'https://www.plurk.com/p/12345'
		new:         extractor.unported
	},
]
