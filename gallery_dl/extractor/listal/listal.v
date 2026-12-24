// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://listal.com
module listal

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?listal\.com'

// site is what the classes have in common.
const site = Class{
	category:      'listal'
	directory_fmt: ['{category}', '{title}']
	filename_fmt:  '{id}_{filename}.{extension}'
	archive_fmt:   '{id}/{filename}'
	root:          'https://www.listal.com'
}

pub const classes = [
	Class{
		...site
		name:        'ListalImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/viewimage/(\d+)'
		example:     'https://www.listal.com/viewimage/12345678'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ListalPeopleExtractor'
		subcategory: 'people'
		pattern:     base_pattern + '/([^/?#]+)/pictures'
		example:     'https://www.listal.com/NAME/pictures'
		new:         extractor.unported
	},
]
