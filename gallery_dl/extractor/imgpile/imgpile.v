// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imgpile.com/
module imgpile

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?imgpile\.com'

// site is what the classes have in common.
const site = Class{
	category:      'imgpile'
	directory_fmt: ['{category}', '{post[author]}', '{post[title]} ({post[id_slug]})']
	archive_fmt:   '{post[id_slug]}_{id}'
	root:          'https://imgpile.com'
}

pub const classes = [
	Class{
		...site
		name:        'ImgpilePostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/p/(\w+)'
		example:     'https://imgpile.com/p/AbCdEfG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgpileUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/u/([^/?#]+)'
		example:     'https://imgpile.com/u/USER'
		new:         extractor.unported
	},
]
