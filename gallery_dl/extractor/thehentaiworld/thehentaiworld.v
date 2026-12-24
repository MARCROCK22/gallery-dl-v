// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://thehentaiworld.com/
module thehentaiworld

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?thehentaiworld\.com'

// site is what the classes have in common.
const site = Class{
	category:         'thehentaiworld'
	filename_fmt:     '{title} ({id}{num:?-//}).{extension}'
	archive_fmt:      '{id}_{num}'
	root:             'https://thehentaiworld.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'ThehentaiworldTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + '/tag/([^/?#]+)'
		example:       'https://thehentaiworld.com/tag/TAG/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ThehentaiworldPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'(/(?:video|(?:[\w-]+-)?hentai-image)s/([^/?#]+))'
		example:     'https://thehentaiworld.com/hentai-images/SLUG/'
		new:         extractor.unported
	},
]
