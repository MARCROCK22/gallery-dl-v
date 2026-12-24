// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.erome.com/
module erome

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?erome\.com'

// site is what the classes have in common.
const site = Class{
	category:      'erome'
	parent:        true
	directory_fmt: ['{category}', '{user}']
	filename_fmt:  '{album_id} {title} {num:>02}.{extension}'
	archive_fmt:   '{album_id}_{num}'
	root:          'https://www.erome.com'
}

pub const classes = [
	Class{
		...site
		name:        'EromeAlbumExtractor'
		subcategory: 'album'
		pattern:     base_pattern + r'/a/(\w+)'
		example:     'https://www.erome.com/a/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'EromeUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?!a/|search\?)([^/?#]+)(?:/?\?([^#]+))?'
		example:     'https://www.erome.com/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'EromeSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search/?\?(q=[^#]+)'
		example:     'https://www.erome.com/search?q=QUERY'
		new:         extractor.unported
	},
]
