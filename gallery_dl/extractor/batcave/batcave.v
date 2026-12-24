// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://batcave.biz/
module batcave

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?batcave\.biz'

// site is what the classes have in common.
const site = Class{
	category: 'batcave'
	root:     'https://batcave.biz'
}

pub const classes = [
	Class{
		...site
		name:          'BatcaveIssueExtractor'
		subcategory:   'issue'
		directory_fmt: ['{category}', '{comic}', '{issue|issue_string:>03}']
		filename_fmt:  '{comic}_{issue|issue_string:>03}_{page:>03}.{extension}'
		archive_fmt:   '{issue_id}_{page}'
		enum_key:      'page'
		pattern:       base_pattern + r'(/reader/\d+/\d+)'
		example:       'https://batcave.biz/reader/12345/123'
		new:           extractor.unported
	},
	Class{
		...site
		name:             'BatcaveComicExtractor'
		subcategory:      'comic'
		categorytransfer: true
		chapterclass:     'BatcaveIssueExtractor'
		pattern:          base_pattern + r'(/\d+(?:-[\w-]*)?\.html)'
		example:          'https://batcave.biz/12345-SLUG.html'
		new:              extractor.unported
	},
]
