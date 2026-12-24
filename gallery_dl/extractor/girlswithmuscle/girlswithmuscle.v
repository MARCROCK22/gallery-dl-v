// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module girlswithmuscle

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?girlswithmuscle\.com'

// site is what the classes have in common.
const site = Class{
	category:      'girlswithmuscle'
	directory_fmt: ['{category}', '{model}']
	filename_fmt:  '{model}_{id}.{extension}'
	archive_fmt:   '{type}_{model}_{id}'
	root:          'https://www.girlswithmuscle.com'
}

pub const classes = [
	Class{
		...site
		name:        'GirlswithmusclePostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(\d+)'
		example:     'https://www.girlswithmuscle.com/12345/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'GirlswithmuscleSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + '/images/(.*)'
		example:     'https://www.girlswithmuscle.com/images/?name=MODEL'
		new:         extractor.unported
	},
]
