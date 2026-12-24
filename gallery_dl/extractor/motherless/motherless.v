// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://motherless.com/
module motherless

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?motherless\.com'

// site is what the classes have in common.
const site = Class{
	category:     'motherless'
	filename_fmt: '{id} {title}.{extension}'
	root:         'https://motherless.com'
}

pub const classes = [
	Class{
		...site
		name:        'MotherlessMediaExtractor'
		subcategory: 'media'
		archive_fmt: '{id}'
		pattern:     base_pattern + '/((?:g/[^/?#]+/|G[IV]?[A-Z0-9]+/)?(?!G)[A-Z0-9]+)'
		example:     'https://motherless.com/ABC123'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'MotherlessGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{uploader}', '{gallery_id} {gallery_title}']
		archive_fmt:   '{gallery_id}_{id}'
		pattern:       base_pattern + '/G([IVG])?([A-Z0-9]+)/?\$'
		example:       'https://motherless.com/GABC123'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'MotherlessGroupExtractor'
		subcategory:   'group'
		directory_fmt: ['{category}', '{uploader}', '{group_id} {group_title}']
		archive_fmt:   '{group_id}_{id}'
		pattern:       base_pattern + '/g([iv]?)/?([a-z0-9_]+)/?\$'
		example:       'https://motherless.com/g/abc123'
		new:           extractor.unported
	},
]
