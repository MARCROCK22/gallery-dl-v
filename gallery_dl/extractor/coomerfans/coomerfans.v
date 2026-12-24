// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://coomerfans.com/
module coomerfans

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?coomerfans\.com'

// site is what the classes have in common.
const site = Class{
	category:      'coomerfans'
	directory_fmt: ['{category}', '{service}', '{username} ({user})']
	filename_fmt:  '{id}_{num}.{extension}'
	archive_fmt:   '{service}_{user}_{id}_{num}'
	root:          'https://coomerfans.com'
}

pub const classes = [
	Class{
		...site
		name:        'CoomerfansPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/p/(\d+)/(\d+)/(\w+)'
		example:     'https://coomerfans.com/p/12345/67890/SERVICE'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CoomerfansCreatorExtractor'
		subcategory: 'creator'
		pattern:     base_pattern + r'/u/(\w+)/(\d+)/([^/?#]+)(?:\?page=(\d+))?'
		example:     'https://coomerfans.com/u/onlyfans/12345/USERNAME'
		new:         extractor.unported
	},
]
