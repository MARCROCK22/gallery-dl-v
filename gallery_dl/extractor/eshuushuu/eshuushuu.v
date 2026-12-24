// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://e-shuushuu.net/
module eshuushuu

import gallery_dl.extractor { Class }
import gallery_dl.util

const base_pattern = r'(?:https?://)?(?:www\.)?e\-shuushuu\.net'

// site is what the classes have in common.
const site = Class{
	category:         'eshuushuu'
	archive_fmt:      '{image_id}'
	root:             'https://e-shuushuu.net'
	useragent:        util.useragent_gallerydl
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'EshuushuuPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/images/(\d+)'
		example:     'https://e-shuushuu.net/images/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'EshuushuuSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + r'/search\?([^&#]+)'
		example:       'https://e-shuushuu.net/search?tags=123'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'EshuushuuPopularExtractor'
		subcategory:   'popular'
		directory_fmt: ['{category}', 'Popular']
		pattern:       base_pattern + r'/images/top(?:\?([^&#]+))?'
		example:       'https://e-shuushuu.net/images/top'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'EshuushuuRecommendedExtractor'
		subcategory:   'recommended'
		directory_fmt: ['{category}', 'Recommended']
		pattern:       base_pattern + r'/recommended(?:\?([^&#]+))?'
		example:       'https://e-shuushuu.net/recommended'
		new:           extractor.unported
	},
]
