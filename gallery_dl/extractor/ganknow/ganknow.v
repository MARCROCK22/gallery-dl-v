// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://ganknow.com/
module ganknow

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?ganknow\.com'

// site is what the classes have in common.
const site = Class{
	category:         'ganknow'
	directory_fmt:    ['{category}', '{user[nickname]}', '{post_id} {title}']
	filename_fmt:     '{num:>02}_{media_id}.{extension}'
	archive_fmt:      '{post_id}_{media_id}'
	root:             'https://ganknow.com'
	cookies_domain:   '.ganknow.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'GanknowPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/post/([0-9a-f-]+)'
		example:     'https://ganknow.com/post/01234567-89ab-cdef-0123-456789abcdef'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'GanknowUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?!post/)(?:u/)?([^/?#]+)(?:\?([^#]+))?'
		example:     'https://ganknow.com/USER'
		new:         extractor.unported
	},
]
