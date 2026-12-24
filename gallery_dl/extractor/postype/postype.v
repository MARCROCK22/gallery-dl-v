// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.postype.com/
module postype

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?postype\.com(?:/[a-z]{2})?'

// site is what the classes have in common.
const site = Class{
	category:         'postype'
	directory_fmt:    ['{category}', '{channel[name]}']
	filename_fmt:     '{post_id}_{num:>03}.{extension}'
	archive_fmt:      '{post_id}_{num}'
	root:             'https://www.postype.com'
	request_interval: '1.0-2.0'
}

pub const classes = [
	Class{
		...site
		name:        'PostypePostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/@[^/?#]+/post/(\d+)'
		example:     'https://www.postype.com/@USER/post/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PostypeChannelExtractor'
		subcategory: 'channel'
		pattern:     base_pattern + '/@([^/?#]+)/?\$'
		example:     'https://www.postype.com/@USER'
		new:         extractor.unported
	},
]
