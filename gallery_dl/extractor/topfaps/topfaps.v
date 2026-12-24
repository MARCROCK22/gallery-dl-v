// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://topfaps.com
module topfaps

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?topfaps\.com'

// site is what the classes have in common.
const site = Class{
	category:       'topfaps'
	directory_fmt:  ['{category}', '{creator}']
	filename_fmt:   '{id}_{filename}.{extension}'
	archive_fmt:    '{type}_{id}'
	root:           'https://topfaps.com'
	cookies_domain: '.topfaps.com'
}

pub const classes = [
	Class{
		...site
		name:        'TopfapsModelExtractor'
		subcategory: 'model'
		pattern:     base_pattern + r'/model/([^/?#]+)(?:/?\?([^#]+))?'
		example:     'https://topfaps.com/model/CREATOR'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TopfapsPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(photo|video)/(\d+)'
		example:     'https://topfaps.com/photo/12345'
		new:         extractor.unported
	},
]
