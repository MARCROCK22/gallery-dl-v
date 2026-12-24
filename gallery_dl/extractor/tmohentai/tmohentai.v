// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tmohentai.com/
module tmohentai

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'TmohentaiGalleryExtractor'
		category:      'tmohentai'
		directory_fmt: ['{category}', '{title} ({gallery_id})']
		root:          'http://tmohentai.com'
		pattern:       r'(?:https?://)?tmohentai\.com/(?:contents|reader)/(\w+)'
		example:       'https://tmohentai.com/contents/12345a67b89c0'
		new:           extractor.unported
	},
]
