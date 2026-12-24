// Copyright 2024-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://agn.ph/
module agnph

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?agn\.ph'

// site is what the classes have in common.
const site = Class{
	category:     'agnph'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	root:         'https://agn.ph'
}

pub const classes = [
	Class{
		...site
		name:          'AgnphTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/gallery/post/(?:\?([^#]+))?$'
		example:       'https://agn.ph/gallery/post/?search=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'AgnphPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/gallery/post/show/(\d+)'
		example:     'https://agn.ph/gallery/post/show/12345/'
		new:         extractor.unported
	},
]
