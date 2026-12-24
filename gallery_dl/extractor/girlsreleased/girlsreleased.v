// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://girlsreleased.com/
module girlsreleased

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?girlsreleased\.com'

// site is what the classes have in common.
const site = Class{
	category:             'girlsreleased'
	root:                 'https://girlsreleased.com'
	request_interval:     '0.5'
	request_interval_min: 0.2
}

pub const classes = [
	Class{
		...site
		name:        'GirlsreleasedSetExtractor'
		subcategory: 'set'
		pattern:     base_pattern + r'/set/(\d+)'
		example:     'https://girlsreleased.com/set/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'GirlsreleasedModelExtractor'
		subcategory: 'model'
		pattern:     base_pattern + r'/model/(\d+(?:/.+)?)'
		example:     'https://girlsreleased.com/model/12345/MODEL'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'GirlsreleasedSiteExtractor'
		subcategory: 'site'
		pattern:     base_pattern + r'/site/([^/?#]+(?:/model/\d+/?.*)?)'
		example:     'https://girlsreleased.com/site/SITE'
		new:         extractor.unported
	},
]
