// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.eporner.com/
module eporner

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'EpornerGalleryExtractor'
		category: 'eporner'
		root:     'https://www.eporner.com'
		pattern:  r'(?:https?://)?(?:www\.)?eporner\.com/gallery/(\w+)(?:/([\w-]+))?'
		example:  'https://www.eporner.com/gallery/GID/SLUG/'
		new:      extractor.unported
	},
]
