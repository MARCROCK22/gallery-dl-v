// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.imagebam.com/
module imagebam

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'imagebam'
	root:     'https://www.imagebam.com'
}

pub const classes = [
	Class{
		...site
		name:          'ImagebamGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{title} {gallery_key}']
		filename_fmt:  '{num:>03} {filename}.{extension}'
		archive_fmt:   '{gallery_key}_{image_key}'
		pattern:       r'(?:https?://)?(?:www\.)?imagebam\.com(/(?:gallery/|view/G)[a-zA-Z0-9]+)'
		example:       'https://www.imagebam.com/view/GID'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ImagebamImageExtractor'
		subcategory: 'image'
		archive_fmt: '{image_key}'
		pattern:     r'(?:https?://)?(?:\w+\.)?imagebam\.com(/(?:image/|view/M|(?:[0-9a-f]{2}/){3})[a-zA-Z0-9]+)'
		example:     'https://www.imagebam.com/view/MID'
		new:         extractor.unported
	},
]
