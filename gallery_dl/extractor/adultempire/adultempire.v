// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.adultempire.com/
module adultempire

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'AdultempireGalleryExtractor'
		category: 'adultempire'
		root:     'https://www.adultempire.com'
		pattern:  r'(?:https?://)?(?:www\.)?adult(?:dvd)?empire\.com(/(\d+)/gallery\.html)'
		example:  'https://www.adultempire.com/12345/gallery.html'
		new:      extractor.unported
	},
]
