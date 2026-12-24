// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://sxypix.com/
module sxypix

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'SxypixGalleryExtractor'
		category: 'sxypix'
		root:     'https://sxypix.com'
		pattern:  r'(?:https?://)?(?:www\.)?sxypix\.com(/w/(\w+))'
		example:  'https://sxypix.com/w/2bbaf1b24a5863d0e73436619bbaa7ee'
		new:      extractor.unported
	},
]
