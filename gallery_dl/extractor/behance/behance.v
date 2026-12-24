// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.behance.net/
module behance

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:         'behance'
	categorytransfer: true
	root:             'https://www.behance.net'
	tls12:            false
	browser:          'firefox'
	request_interval: '2.0-4.0'
}

pub const classes = [
	Class{
		...site
		name:             'BehanceGalleryExtractor'
		subcategory:      'gallery'
		categorytransfer: false
		directory_fmt:    ['{category}', '{owners:J, }', '{id} {name}']
		filename_fmt:     '{category}_{id}_{num:>02}.{extension}'
		archive_fmt:      '{id}_{num}'
		pattern:          r'(?:https?://)?(?:www\.)?behance\.net/gallery/(\d+)'
		example:          'https://www.behance.net/gallery/12345/TITLE'
		new:              extractor.unported
	},
	Class{
		...site
		name:        'BehanceUserExtractor'
		subcategory: 'user'
		pattern:     r'(?:https?://)?(?:www\.)?behance\.net/([^/?#]+)/?$'
		example:     'https://www.behance.net/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BehanceCollectionExtractor'
		subcategory: 'collection'
		pattern:     r'(?:https?://)?(?:www\.)?behance\.net/collection/(\d+)'
		example:     'https://www.behance.net/collection/12345/TITLE'
		new:         extractor.unported
	},
]
