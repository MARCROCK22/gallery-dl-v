// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.imagepond.net/
module imagepond

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?imagepond\.net'

// site is what the classes have in common.
const site = Class{
	category:      'imagepond'
	basecategory:  'chevereto'
	parent:        true
	directory_fmt: ['{category}', '{user}', '{album}']
	archive_fmt:   '{id}'
	root:          'https://www.imagepond.net'
}

pub const classes = [
	Class{
		...site
		name:        'ImagepondFileExtractor'
		subcategory: 'file'
		pattern:     base_pattern + '(/(?:i(?:mg|mage)?|video)/[^/?#]+)'
		example:     'https://www.imagepond.net/i/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImagepondAlbumExtractor'
		subcategory: 'album'
		pattern:     base_pattern + '/a(?:lbum)?/(.+)'
		example:     'https://www.imagepond.net/a/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImagepondUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?:user/)?(.+)'
		example:     'https://www.imagepond.net/user/USER'
		new:         extractor.unported
	},
]
