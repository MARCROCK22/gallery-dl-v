// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hotleak.vip/
module hotleak

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?hotleak\.vip'

// site is what the classes have in common.
const site = Class{
	category:      'hotleak'
	directory_fmt: ['{category}', '{creator}']
	filename_fmt:  '{creator}_{id}.{extension}'
	archive_fmt:   '{type}_{creator}_{id}'
	root:          'https://hotleak.vip'
}

pub const classes = [
	Class{
		...site
		name:        'HotleakPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(?!(?:hot|creators|videos|photos)(?:$|/))([^/]+)/(photo|video)/(\d+)'
		example:     'https://hotleak.vip/MODEL/photo/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'HotleakCreatorExtractor'
		subcategory: 'creator'
		pattern:     base_pattern + '/(?!(?:hot|creators|videos|photos)(?:\$|/))([^/?#]+)/?\$'
		example:     'https://hotleak.vip/MODEL'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'HotleakCategoryExtractor'
		subcategory: 'category'
		pattern:     base_pattern + r'/(hot|creators|videos|photos)(?:/?\?([^#]+))?'
		example:     'https://hotleak.vip/photos'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'HotleakSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search(?:/?\?([^#]+))'
		example:     'https://hotleak.vip/search?search=QUERY'
		new:         extractor.unported
	},
]
