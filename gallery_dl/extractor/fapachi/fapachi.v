// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fapachi.com/
module fapachi

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'fapachi'
	root:     'https://fapachi.com'
}

pub const classes = [
	Class{
		...site
		name:          'FapachiPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{user}']
		filename_fmt:  '{user}_{id}.{extension}'
		archive_fmt:   '{user}_{id}'
		pattern:       r'(?:https?://)?(?:www\.)?fapachi\.com/(?!search/)([^/?#]+)/media/(\d+)'
		example:       'https://fapachi.com/MODEL/media/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'FapachiUserExtractor'
		subcategory: 'user'
		pattern:     r'(?:https?://)?(?:www\.)?fapachi\.com/(?!search(?:/|$))([^/?#]+)(?:/page/(\d+))?$'
		example:     'https://fapachi.com/MODEL'
		new:         extractor.unported
	},
]
