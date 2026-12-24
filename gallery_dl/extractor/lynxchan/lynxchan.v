// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for LynxChan Imageboards
module lynxchan

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('lynxchan', [
	Instance{
		category: 'bbw-chan'
		root:     'https://bbw-chan.link'
		pattern:  r'bbw-chan\.(?:link|nl)'
	},
	Instance{
		category: 'kohlchan'
		root:     'https://kohlchan.net'
		pattern:  r'kohlchan\.net'
	},
	Instance{
		category: 'endchan'
		pattern:  r'endchan\.(?:org|net|gg)'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'lynxchan'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'LynxchanThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{boardUri}', '{threadId} {subject|message[:50]}']
		filename_fmt:  '{postId}{num:?-//} {filename}.{extension}'
		archive_fmt:   '{boardUri}_{postId}_{num}'
		pattern:       r'/([^/?#]+)/res/(\d+)'
		example:       'https://endchan.org/a/res/12345.html'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'LynxchanBoardExtractor'
		subcategory: 'board'
		pattern:     r'/([^/?#]+)(?:/index|/catalog|/\d+|/?$)'
		example:     'https://endchan.org/a/'
		new:         extractor.unported
	},
]
