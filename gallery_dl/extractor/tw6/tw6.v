// Copyright 2026 Mike Fährmann
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tw6.jp/
module tw6

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?tw6\.jp/gallery'

// site is what the classes have in common.
const site = Class{
	category:      'tw6'
	directory_fmt: ['{category}', '{master_name}']
	filename_fmt:  '{character_name}_{illust_id}.{extension}'
	archive_fmt:   '{illust_id}'
	root:          'https://tw6.jp'
}

pub const classes = [
	Class{
		...site
		name:        'Tw6UserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/master/?\?master_id=(\d+)'
		example:     'https://tw6.jp/gallery/master/?master_id=12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'Tw6PostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/?\?id=(\d+)'
		example:     'https://tw6.jp/gallery/?id=12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'Tw6SearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search_tags}']
		pattern:       base_pattern + r'/search/?\?([^#]+)'
		example:       'https://tw6.jp/gallery/search?word=QUERY'
		new:           extractor.unported
	},
]
