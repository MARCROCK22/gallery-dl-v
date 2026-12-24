// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://urlgalleries.com/
module urlgalleries

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:             'UrlgalleriesGalleryExtractor'
		category:         'urlgalleries'
		parent:           true
		root:             'https://urlgalleries.com'
		request_interval: '0.5-1.5'
		pattern:          r'(?:https?://)?(?:\w+\.)?urlgalleries\.com/([^/?#]+)/(\d+)(/[^/?#]+)?'
		example:          'https://urlgalleries.com/BLOG/12345/TITLE'
		new:              extractor.unported
	},
]
