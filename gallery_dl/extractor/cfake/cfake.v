// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cfake.com/
module cfake

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?cfake\.com'

// site is what the classes have in common.
const site = Class{
	category:      'cfake'
	directory_fmt: ['{category}', '{type}', '{type_name} ({type_id})']
	filename_fmt:  '{category}_{type_name}_{id}.{extension}'
	archive_fmt:   '{id}'
	root:          'https://cfake.com'
}

pub const classes = [
	Class{
		...site
		name:        'CfakeCelebrityExtractor'
		subcategory: 'celebrity'
		pattern:     base_pattern + r'/images/(celebrity)/([^/?#]+)/(\d+)()(?:/p(\d+))?'
		example:     'https://cfake.com/images/celebrity/NAME/123'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CfakeCategoryExtractor'
		subcategory: 'category'
		pattern:     base_pattern + r'/images/(categories)/([^/?#]+)/(\d+)()(?:/p(\d+))?'
		example:     'https://cfake.com/images/categories/NAME/123'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CfakeCreatedExtractor'
		subcategory: 'created'
		pattern:     base_pattern + r'/images/(created)/([^/?#]+)/(\d+)/(\d+)(?:/p(\d+))?'
		example:     'https://cfake.com/images/created/NAME/12345/123'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CfakeCountryExtractor'
		subcategory: 'country'
		pattern:     base_pattern + r'/images/(country)/([^/?#]+)/(\d+)/(\d+)(?:/p(\d+))?'
		example:     'https://cfake.com/images/country/NAME/12345/123'
		new:         extractor.unported
	},
]
