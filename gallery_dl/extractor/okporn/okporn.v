// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://ok.porn/
module okporn

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'OkpornGalleryExtractor'
		category: 'okporn'
		root:     'https://ok.porn'
		pattern:  r'(?:https?://)?(?:www\.)?ok\.porn/albums/(\d+)'
		example:  'https://ok.porn/albums/12345/'
		new:      extractor.unported
	},
]
