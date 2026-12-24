// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imageshack.com/
module imageshack

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?imageshack\.com'

// site is what the classes have in common.
const site = Class{
	category:      'imageshack'
	directory_fmt: ['{category}', '{owner[username]}']
	filename_fmt:  '{date:%Y-%m-%d} {id}{title:? - //[:230]}.{extension}'
	archive_fmt:   '{id}'
	root:          'https://imageshack.com'
}

pub const classes = [
	Class{
		...site
		name:        'ImageshackImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + '/i/([^/?#]+)'
		example:     'https://imageshack.com/i/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'ImageshackGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{owner[username]}', '{gallery[title]} ({gallery[id]})']
		archive_fmt:   '{gallery[id]}/{id}'
		pattern:       base_pattern + '/a/([^/?#]+)'
		example:       'https://imageshack.com/a/ID'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ImageshackUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/user/([^/?#]+)'
		example:     'https://imageshack.com/user/USER'
		new:         extractor.unported
	},
]
