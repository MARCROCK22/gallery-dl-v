// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://toyhou.se/
module toyhouse

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:      'toyhouse'
	directory_fmt: ['{category}', '{user|artists!S}']
	archive_fmt:   '{id}'
	root:          'https://toyhou.se'
}

pub const classes = [
	Class{
		...site
		name:        'ToyhouseArtExtractor'
		subcategory: 'art'
		pattern:     r'(?:https?://)?(?:www\.)?toyhou\.se/([^/?#]+)/art'
		example:     'https://www.toyhou.se/USER/art'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ToyhouseImageExtractor'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:(?:www\.)?toyhou\.se/~images|f\d+\.toyhou\.se/file/[^/?#]+/(?:image|watermark)s)/(\d+)'
		example:     'https://toyhou.se/~images/12345'
		new:         extractor.unported
	},
]
