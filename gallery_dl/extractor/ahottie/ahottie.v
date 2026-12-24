// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://ahottie.top/
module ahottie

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?ahottie\.top'

// site is what the classes have in common.
const site = Class{
	category: 'ahottie'
	root:     'https://ahottie.top'
}

pub const classes = [
	Class{
		...site
		name:          'AhottieGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{date:%Y-%m-%d} {title} ({gallery_id})']
		filename_fmt:  '{num:>03}.{extension}'
		archive_fmt:   '{gallery_id}_{num}_{filename}'
		pattern:       base_pattern + r'(/albums/(\w+))'
		example:       'https://ahottie.top/albums/1234567890'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'AhottieTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '/tags/([^/?#]+)'
		example:     'https://ahottie.top/tags/TAG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'AhottieSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search/?\?([^#]+)'
		example:     'https://ahottie.top/search?kw=QUERY'
		new:         extractor.unported
	},
]
