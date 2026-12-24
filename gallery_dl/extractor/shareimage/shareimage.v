// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.share-image.com/
module shareimage

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'ShareimageGalleryExtractor'
		category: 'shareimage'
		root:     'https://www.share-image.com'
		pattern:  r'(?:https?://)?(?:www\.)?share-image\.com(/(\d+)[^/?#]*)'
		example:  'https://www.share-image.com/12345-TITLE'
		new:      extractor.unported
	},
]
