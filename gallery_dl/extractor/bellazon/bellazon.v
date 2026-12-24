// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.bellazon.com/
module bellazon

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?bellazon\.com/main'

// site is what the classes have in common.
const site = Class{
	category:      'bellazon'
	directory_fmt: ['{category}', '{thread[section]}', '{thread[title]} ({thread[id]})']
	filename_fmt:  '{post[id]}_{num:>02}_{id}_{filename}.{extension}'
	archive_fmt:   '{post[id]}/{id}_{filename}'
	root:          'https://www.bellazon.com/main'
}

pub const classes = [
	Class{
		...site
		name:        'BellazonPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'(/topic/\d+-[^/?#]+(?:/page/\d+)?)/?#(?:findC|c)omment-(\d+)'
		example:     'https://www.bellazon.com/main/topic/123-SLUG/#findComment-12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BellazonThreadExtractor'
		subcategory: 'thread'
		pattern:     base_pattern + r'(/topic/\d+-[^/?#]+)(?:/page/(\d+))?'
		example:     'https://www.bellazon.com/main/topic/123-SLUG/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BellazonForumExtractor'
		subcategory: 'forum'
		pattern:     base_pattern + r'(/forum/\d+-[^/?#]+)(?:/page/(\d+))?'
		example:     'https://www.bellazon.com/main/forum/123-SLUG/'
		new:         extractor.unported
	},
]
