// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://h.mg-renders.net/ and https://a.mg-renders.net/
module mgrenders

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?([ah])\.mg\-renders\.net'

// site is what the classes have in common.
const site = Class{
	category:       'mgrenders'
	root:           'https://a.mg-renders.net'
	cookies_domain: '.mg-renders.net'
}

pub const classes = [
	Class{
		...site
		name:         'MgrendersPostExtractor'
		subcategory:  'post'
		filename_fmt: '{date:%Y-%m-%d} {title}.{extension}'
		archive_fmt:  '{post_url}'
		pattern:      base_pattern + r'(/\d{4}/\d{2}/[\w-]+)'
		example:      'https://a.mg-renders.net/2020/12/SLUG-12345.html'
		new:          extractor.unported
	},
	Class{
		...site
		name:        'MgrendersSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + '/search/label/([^/?#]+)'
		example:     'https://a.mg-renders.net/search/label/LABEL'
		new:         extractor.unported
	},
]
