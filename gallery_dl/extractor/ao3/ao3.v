// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://archiveofourown.org/
module ao3

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?a(?:rchiveofourown|o3)\.(?:org|com|net)'

// site is what the classes have in common.
const site = Class{
	category:         'ao3'
	categorytransfer: true
	root:             'https://archiveofourown.org'
	cookies_domain:   '.archiveofourown.org'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'Ao3WorkExtractor'
		subcategory:   'work'
		directory_fmt: ['{category}', '{author}']
		filename_fmt:  '{id} {title}.{extension}'
		archive_fmt:   '{id}.{extension}'
		pattern:       base_pattern + r'/works/(\d+)'
		example:       'https://archiveofourown.org/works/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'Ao3SeriesExtractor'
		subcategory: 'series'
		pattern:     base_pattern + r'(/series/(\d+))'
		example:     'https://archiveofourown.org/series/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'Ao3TagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'(/tags/([^/?#]+)/works(?:/?\?.+)?)'
		example:     'https://archiveofourown.org/tags/TAG/works'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'Ao3SearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'(/works/search/?\?.+)'
		example:     'https://archiveofourown.org/works/search?work_search[query]=air'
		new:         extractor.unported
	},
	Class{
		...site
		name:           'Ao3UserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + r'/users/([^/?#]+(?:/pseuds/[^/?#]+)?)(?:/profile)?/?(?:$|\?|#)'
		example:        'https://archiveofourown.org/users/USER'
		new:            extractor.unported
	},
	Class{
		...site
		name:        'Ao3UserWorksExtractor'
		subcategory: 'user-works'
		pattern:     base_pattern + r'(/users/([^/?#]+)/(?:pseuds/([^/?#]+)/)?works(?:/?\?.+)?)'
		example:     'https://archiveofourown.org/users/USER/works'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'Ao3UserSeriesExtractor'
		subcategory: 'user-series'
		pattern:     base_pattern + r'(/users/([^/?#]+)/(?:pseuds/([^/?#]+)/)?series(?:/?\?.+)?)'
		example:     'https://archiveofourown.org/users/USER/series'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'Ao3UserBookmarkExtractor'
		subcategory: 'user-bookmark'
		pattern:     base_pattern + r'(/users/([^/?#]+)/(?:pseuds/([^/?#]+)/)?bookmarks(?:/?\?.+)?)'
		example:     'https://archiveofourown.org/users/USER/bookmarks'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'Ao3SubscriptionsExtractor'
		subcategory: 'subscriptions'
		pattern:     base_pattern + r'(/users/([^/?#]+)/subscriptions(?:/?\?.+)?)'
		example:     'https://archiveofourown.org/users/USER/subscriptions'
		new:         extractor.unported
	},
]
