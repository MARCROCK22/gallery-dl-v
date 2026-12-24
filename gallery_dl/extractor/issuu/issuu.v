// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://issuu.com/
module issuu

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'issuu'
	root:     'https://issuu.com'
}

pub const classes = [
	Class{
		...site
		name:          'IssuuPublicationExtractor'
		subcategory:   'publication'
		directory_fmt: ['{category}', '{document[username]}',
			'{document[date]:%Y-%m-%d} {document[title]}']
		filename_fmt:  '{num:>03}.{extension}'
		archive_fmt:   '{document[publicationId]}_{num}'
		pattern:       r'(?:https?://)?issuu\.com(/[^/?#]+/docs/[^/?#]+)'
		example:       'https://issuu.com/issuu/docs/TITLE/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'IssuuUserExtractor'
		subcategory: 'user'
		pattern:     r'(?:https?://)?issuu\.com/([^/?#]+)(?:/(\d*))?$'
		example:     'https://issuu.com/USER'
		new:         extractor.unported
	},
]
