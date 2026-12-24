// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://nudostar.tv/
module nudostar

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:[a-z]{2}.)?nudostar\.tv'

// site is what the classes have in common.
const site = Class{
	category:      'nudostar'
	directory_fmt: ['{category}', '{gallery_id} {title}']
	filename_fmt:  '{category}_{gallery_id}_{num:>03}.{extension}'
	archive_fmt:   '{gallery_id}_{num}'
	root:          'https://nudostar.tv'
}

pub const classes = [
	Class{
		...site
		name:        'NudostarModelExtractor'
		subcategory: 'model'
		pattern:     base_pattern + '(/models/([^/?#]+)/?)\$'
		example:     'https://nudostar.tv/models/MODEL/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NudostarImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'(/models/([^/?#]+)/(\d+)/)'
		example:     'https://nudostar.tv/models/MODEL/123/'
		new:         extractor.unported
	},
]
