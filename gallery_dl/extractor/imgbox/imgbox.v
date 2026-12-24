// Copyright 2014-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imgbox.com/
module imgbox

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'imgbox'
	root:     'https://imgbox.com'
}

pub const classes = [
	Class{
		...site
		name:          'ImgboxGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{title} - {gallery_key}']
		filename_fmt:  '{num:>03}-{filename}.{extension}'
		archive_fmt:   '{gallery_key}_{image_key}'
		pattern:       r'(?:https?://)?(?:www\.)?imgbox\.com/g/([A-Za-z0-9]{10})'
		example:       'https://imgbox.com/g/12345abcde'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ImgboxImageExtractor'
		subcategory: 'image'
		archive_fmt: '{image_key}'
		pattern:     r'(?:https?://)?(?:(?:www\.|i\.)?imgbox\.com|images\d+\.imgbox\.com/[0-9a-f]{2}/[0-9a-f]{2})/([A-Za-z0-9]{8})'
		example:     'https://imgbox.com/1234abcd'
		new:         extractor.unported
	},
]
