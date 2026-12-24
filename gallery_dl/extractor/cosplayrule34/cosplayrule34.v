// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cosplayrule34.com/
module cosplayrule34

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?cosplayrule34\.com(?:/[a-z]{2})?'

// site is what the classes have in common.
const site = Class{
	category:         'cosplayrule34'
	directory_fmt:    ['{category}', '{title}']
	filename_fmt:     '{id}_{num}.{extension}'
	archive_fmt:      '{id}_{num}'
	root:             'https://cosplayrule34.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'Cosplayrule34PostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'https://cosplayrule34.com/post/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'Cosplayrule34ListingExtractor'
		subcategory: 'listing'
		pattern:     base_pattern + r'(/(model|cosplay|fandom|category|search)/[^/?#]+(?:/?\?[^#]+)?)'
		example:     'https://cosplayrule34.com/model/MODEL'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'Cosplayrule34TopExtractor'
		subcategory: 'top'
		pattern:     base_pattern + r'(/top(?:/?\?[^#]+)?)$'
		example:     'https://cosplayrule34.com/top'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'Cosplayrule34PostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + r'(/?(?:\?[^#]+)?)$'
		example:     'https://cosplayrule34.com/'
		new:         extractor.unported
	},
]
