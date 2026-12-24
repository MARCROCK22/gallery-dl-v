// Copyright 2023-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://vipergirls.to/
module vipergirls

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?vipergirls\.to'

// site is what the classes have in common.
const site = Class{
	category:             'vipergirls'
	root:                 'https://vipergirls.to'
	cookies_domain:       '.vipergirls.to'
	request_interval:     '0.5'
	request_interval_min: 0.2
}

pub const classes = [
	Class{
		...site
		name:        'VipergirlsThreadExtractor'
		subcategory: 'thread'
		pattern:     base_pattern + r'/threads/(\d+)(?:-[^/?#]+)?(/page\d+)?(?:$|#|\?(?!p=))'
		example:     'https://vipergirls.to/threads/12345-TITLE'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'VipergirlsPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/threads/(\d+)(?:-[^/?#]+)?\?p=\d+[^#]*#post(\d+)'
		example:     'https://vipergirls.to/threads/12345-TITLE?p=23456#post23456'
		new:         extractor.unported
	},
]
