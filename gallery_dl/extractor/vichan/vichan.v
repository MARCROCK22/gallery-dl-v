// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for vichan imageboards
module vichan

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('vichan', [
	Instance{
		category: '8kun'
		root:     'https://8kun.top'
		pattern:  r'8kun\.top'
	},
	Instance{
		category: 'smugloli'
		pattern:  r'smuglo(?:\.li|li\.net)'
	},
	Instance{
		category: 'gurochan'
		root:     'https://boards.guro.cx'
		pattern:  r'boards\.guro\.cx'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'vichan'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'VichanThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} {title}']
		filename_fmt:  '{time}{num:?-//} {filename}.{extension}'
		archive_fmt:   '{board}_{thread}_{tim}'
		pattern:       r'/([^/?#]+)/res/(\d+)'
		example:       'https://8kun.top/a/res/12345.html'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'VichanBoardExtractor'
		subcategory: 'board'
		pattern:     r'/([^/?#]+)(?:/index|/catalog|/\d+|/?$)'
		example:     'https://8kun.top/a/'
		new:         extractor.unported
	},
]
