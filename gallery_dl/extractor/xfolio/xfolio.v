// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://xfolio.jp/
module xfolio

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?xfolio\.jp(?:/[^/?#]+)?'

// site is what the classes have in common.
const site = Class{
	category:         'xfolio'
	directory_fmt:    ['{category}', '{creator_slug}', '{work_id}']
	filename_fmt:     '{work_id}_{image_id}.{extension}'
	archive_fmt:      '{work_id}_{image_id}'
	root:             'https://xfolio.jp'
	cookies_domain:   '.xfolio.jp'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'XfolioWorkExtractor'
		subcategory: 'work'
		pattern:     base_pattern + r'/portfolio/([^/?#]+)/works/(\d+)'
		example:     'https://xfolio.jp/portfolio/USER/works/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'XfolioUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/portfolio/([^/?#]+)(?:/works)?/?(?:$|\?|#)'
		example:     'https://xfolio.jp/portfolio/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'XfolioSeriesExtractor'
		subcategory: 'series'
		pattern:     base_pattern + r'/portfolio/([^/?#]+)/series/(\d+)'
		example:     'https://xfolio.jp/portfolio/USER/series/12345'
		new:         extractor.unported
	},
]
