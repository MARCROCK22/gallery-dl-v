// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for jschan Imageboards
module jschan

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('jschan', [
	Instance{
		category: '94chan'
		root:     'https://94chan.org'
		pattern:  r'94chan\.org'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'jschan'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'JschanThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{threadId} {subject|nomarkup[:50]}']
		filename_fmt:  '{postId}{num:?-//} {filename}.{extension}'
		archive_fmt:   '{board}_{postId}_{num}'
		pattern:       r'/([^/?#]+)/thread/(\d+)\.html'
		example:       'https://94chan.org/a/thread/12345.html'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'JschanBoardExtractor'
		subcategory: 'board'
		pattern:     r'/([^/?#]+)(?:/index\.html|/catalog\.html|/\d+\.html|/?$)'
		example:     'https://94chan.org/a/'
		new:         extractor.unported
	},
]
