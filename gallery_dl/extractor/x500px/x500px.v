// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://500px.com/
module x500px

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:web\.)?500px\.com'

// site is what the classes have in common.
const site = Class{
	category:       '500px'
	directory_fmt:  ['{category}', '{user[username]}']
	filename_fmt:   '{id}_{name}.{extension}'
	archive_fmt:    '{id}'
	root:           'https://500px.com'
	cookies_domain: '.500px.com'
}

pub const classes = [
	Class{
		...site
		name:        '_500pxUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?!photo/|liked)(?:p/)?([^/?#]+)/?(?:\$|[?#])'
		example:     'https://500px.com/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:          '_500pxGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{user[username]}', '{gallery[name]}']
		pattern:       base_pattern + '/(?!photo/)(?:p/)?([^/?#]+)/galleries/([^/?#]+)'
		example:       'https://500px.com/USER/galleries/GALLERY'
		new:           extractor.unported
	},
	Class{
		...site
		name:        '_500pxFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     base_pattern + '/liked/?\$'
		example:     'https://500px.com/liked'
		new:         extractor.unported
	},
	Class{
		...site
		name:        '_500pxImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/photo/(\d+)'
		example:     'https://500px.com/photo/12345/TITLE'
		new:         extractor.unported
	},
]
