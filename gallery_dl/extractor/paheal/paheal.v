// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://rule34.paheal.net/
module paheal

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:     'paheal'
	basecategory: 'shimmie2'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	archive_fmt:  '{id}'
	root:         'https://rule34.paheal.net'
}

pub const classes = [
	Class{
		...site
		name:          'PahealTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       r'(?:https?://)?(?:rule34|rule63|cosplay)\.paheal\.net/post/list/([^/?#]+)'
		example:       'https://rule34.paheal.net/post/list/TAG/1'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'PahealPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?(?:rule34|rule63|cosplay)\.paheal\.net/post/view/(\d+)'
		example:     'https://rule34.paheal.net/post/view/12345'
		new:         extractor.unported
	},
]
