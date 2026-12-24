// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://readcomiconline.li/
module readcomiconline

import gallery_dl.extractor { Class }

const base_pattern = r'(?i)(?:https?://)?(?:www\.)?readcomiconline\.(?:li|to)'

// site is what the classes have in common.
const site = Class{
	category:         'readcomiconline'
	directory_fmt:    ['{category}', '{comic}', '{issue:>03}']
	filename_fmt:     '{comic}_{issue:>03}_{page:>03}.{extension}'
	archive_fmt:      '{issue_id}_{page}'
	root:             'https://readcomiconline.li'
	request_interval: '3.0-6.0'
}

pub const classes = [
	Class{
		...site
		name:        'ReadcomiconlineIssueExtractor'
		subcategory: 'issue'
		enum_key:    'page'
		pattern:     base_pattern + r'(/Comic/[^/?#]+/[^/?#]+\?)([^#]+)'
		example:     'https://readcomiconline.li/Comic/TITLE/Issue-123?id=12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:             'ReadcomiconlineComicExtractor'
		subcategory:      'comic'
		categorytransfer: true
		chapterclass:     'ReadcomiconlineIssueExtractor'
		pattern:          base_pattern + '(/Comic/[^/?#]+/?)\$'
		example:          'https://readcomiconline.li/Comic/TITLE'
		new:              extractor.unported
	},
	Class{
		...site
		name:        'ReadcomiconlineTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '(/(Artist|Genre|Publisher|Writer|)/([^/?#]+)(?:/[^/?#]+)?)'
		example:     'https://readcomiconline.li/Artist/NAME'
		new:         extractor.unported
	},
]
