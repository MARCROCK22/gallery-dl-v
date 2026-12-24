// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://lefty.pictures/
module leftybooru

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?lefty\.pictures'

// site is what the classes have in common.
const site = Class{
	category:     'leftybooru'
	basecategory: 'shimmie2'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	archive_fmt:  '{id}'
	root:         'https://lefty.pictures'
}

pub const classes = [
	Class{
		...site
		name:        'LeftybooruPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/post/view/(\d+)'
		example:     'https://lefty.pictures/post/view/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'LeftybooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + r'/post/list/(?:([^/?#]+)/)?(\d+)'
		example:       'https://lefty.pictures/post/list/TAG/1'
		new:           extractor.unported
	},
]
