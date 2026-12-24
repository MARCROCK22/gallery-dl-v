// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://pornstars.tube/
module pornstarstube

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'PornstarstubeGalleryExtractor'
		category: 'pornstarstube'
		root:     'https://pornstars.tube'
		pattern:  r'(?:https?://)?(?:www\.)?pornstars\.tube/albums/(\d+)(?:/([\w-]+))?'
		example:  'https://pornstars.tube/albums/12345/SLUG/'
		new:      extractor.unported
	},
]
