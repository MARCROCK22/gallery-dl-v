// Copyright 2015-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imgth.com/
module imgth

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'ImgthGalleryExtractor'
		category: 'imgth'
		root:     'https://imgth.com'
		pattern:  r'(?:https?://)?(?:www\.)?imgth\.com/gallery/(\d+)'
		example:  'https://imgth.com/gallery/123/TITLE'
		new:      extractor.unported
	},
]
