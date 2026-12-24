// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for kokonotsuba imageboards
module kokonotsuba

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('kokonotsuba', [
	Instance{
		category: 'gurochan'
		pattern:  r'boards\.guro\.(?:st|cx)?'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'kokonotsuba'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'KokonotsubaThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} {title}']
		filename_fmt:  '{date} {file_name}.{extension}'
		archive_fmt:   '{board}_{thread}_{file_id}'
		pattern:       r'/([^/?#]+)/(?:uid:([^/?#]+)|koko\.php\?res=(\d+)(?:&page=(\d+))?)'
		example:       'https://boards.guro.st/BOARD/koko.php?res=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'KokonotsubaBoardExtractor'
		subcategory: 'board'
		pattern:     r'/([^/?#]+)(?:/(?:koko\.php\?page=)?(\d+))?'
		example:     'https://boards.guro.st/art/'
		new:         extractor.unported
	},
]
