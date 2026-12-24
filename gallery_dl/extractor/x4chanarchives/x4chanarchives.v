// Copyright 2023-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://4chanarchives.com/
module x4chanarchives

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: '4chanarchives'
	root:     'https://4chanarchives.com'
}

pub const classes = [
	Class{
		...site
		name:          '_4chanarchivesThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} - {title}']
		filename_fmt:  '{no}-{filename}.{extension}'
		archive_fmt:   '{board}_{thread}_{no}'
		referer:       false
		pattern:       r'(?:https?://)?4chanarchives\.com/board/([^/?#]+)/thread/(\d+)'
		example:       'https://4chanarchives.com/board/a/thread/12345/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        '_4chanarchivesBoardExtractor'
		subcategory: 'board'
		pattern:     r'(?:https?://)?4chanarchives\.com/board/([^/?#]+)(?:/(\d+))?/?$'
		example:     'https://4chanarchives.com/board/a/'
		new:         extractor.unported
	},
]
