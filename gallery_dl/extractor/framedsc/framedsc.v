//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://framedsc.com/
module framedsc

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:cdn\.|www\.)?framedsc.com'

// site is what the classes have in common.
const site = Class{
	category:    'framedsc'
	archive_fmt: '{filename}'
}

pub const classes = [
	Class{
		...site
		name:        'FramedscImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/HallOfFramed/?\?[^#]*\bimageId=(\d+)'
		example:     'https://framedsc.com/HallOfFramed/?imageId=12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FramedscRawExtractor'
		subcategory: 'raw'
		pattern:     base_pattern + '/images(/[^/?#]+)'
		example:     'https://cdn.framedsc.com/images/12345_NAME.EXT'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FramedscSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/HallOfFramed/?\?(?![^#]*\bimageId=)([^#]*)'
		example:     'https://framedsc.com/HallOfFramed/?author=AUTHOR&title=TITLE'
		new:         extractor.unported
	},
]
