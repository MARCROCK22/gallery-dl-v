// Copyright 2026 Shinei Nouzen
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.sakuhentai.net/
module sakuhentai

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'SakuhentaiGalleryExtractor'
		category: 'sakuhentai'
		root:     'https://www.sakuhentai.net'
		pattern:  r'(?:https?://)?(?:www\.)?sakuhentai\.net/([^/?&#]+)/?$'
		example:  'https://www.sakuhentai.net/GALLERY-SLUG/'
		new:      extractor.unported
	},
]
