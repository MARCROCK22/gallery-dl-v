// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://myhentaigallery.com/
module myhentaigallery

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?myhentaigallery\.com'

// site is what the classes have in common.
const site = Class{
	category: 'myhentaigallery'
	root:     'https://myhentaigallery.com'
}

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'MyhentaigalleryGalleryExtractor'
		category:      'myhentaigallery'
		directory_fmt: ['{category}', '{gallery_id} {artist:?[/] /J, }{title}']
		root:          'https://myhentaigallery.com'
		pattern:       base_pattern + r'/g(?:allery/(?:thumbnails|show))?/(\d+)'
		example:       'https://myhentaigallery.com/g/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'MyhentaigalleryTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'(/g/(artist|category|group|parody)/(\d+).*)'
		example:     'https://myhentaigallery.com/g/category/123'
		new:         extractor.unported
	},
]
