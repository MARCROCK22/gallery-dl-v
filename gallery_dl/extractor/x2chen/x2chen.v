// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for 2chen boards
module x2chen

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('2chen', [
	Instance{
		category: 'sturdychan'
		root:     'https://sturdychan.help'
		pattern:  r'(?:sturdychan\.help|2chen\.(?:moe|club))'
	},
	Instance{
		category: 'schan'
		root:     'https://schan.help'
		pattern:  r'schan\.help'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: '2chen'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          '_2chenThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} {title}']
		filename_fmt:  '{time} {filename}.{extension}'
		archive_fmt:   '{board}_{thread}_{no}_{time}'
		pattern:       r'/([^/?#]+)/(\d+)'
		example:       'https://sturdychan.help/a/12345/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        '_2chenBoardExtractor'
		subcategory: 'board'
		pattern:     '/([^/?#]+)(?:/catalog|/?\$)'
		example:     'https://sturdychan.help/a/'
		new:         extractor.unported
	},
]
