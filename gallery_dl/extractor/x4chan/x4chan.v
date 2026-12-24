// Copyright 2015-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.4chan.org/
module x4chan

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: '4chan'
}

pub const classes = [
	Class{
		...site
		name:          '_4chanThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} {title}']
		filename_fmt:  '{tim} {filename}.{extension}'
		archive_fmt:   '{board}_{thread}_{tim}'
		pattern:       r'(?:https?://)?boards\.4chan(?:nel)?\.org/([^/]+)/thread/(\d+)'
		example:       'https://boards.4channel.org/a/thread/12345/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        '_4chanBoardExtractor'
		subcategory: 'board'
		pattern:     r'(?:https?://)?boards\.4chan(?:nel)?\.org/([^/?#]+)/\d*$'
		example:     'https://boards.4channel.org/a/'
		new:         extractor.unported
	},
]
