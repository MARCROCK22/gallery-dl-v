// Copyright 2020 Leonid "Bepis" Pavel
// Copyright 2023-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imgchest.com/
module imagechest

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?imgchest\.com'

// site is what the classes have in common.
const site = Class{
	category: 'imagechest'
	root:     'https://imgchest.com'
}

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'ImagechestGalleryExtractor'
		category: 'imagechest'
		root:     'https://imgchest.com'
		pattern:  base_pattern + '/p/([A-Za-z0-9]{11})'
		example:  'https://imgchest.com/p/abcdefghijk'
		new:      extractor.unported
	},
	Class{
		...site
		name:        'ImagechestUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/u/([^/?#]+)'
		example:     'https://imgchest.com/u/USER'
		new:         extractor.unported
	},
]
