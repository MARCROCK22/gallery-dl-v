// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://2ch.org/
module x2ch

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?2ch\.(org|su|life|hk)'

// site is what the classes have in common.
const site = Class{
	category: '2ch'
	root:     'https://2ch.org'
}

pub const classes = [
	Class{
		...site
		name:          '_2chThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} {title}']
		filename_fmt:  '{tim}{filename:? //}.{extension}'
		archive_fmt:   '{board}_{thread}_{tim}'
		pattern:       base_pattern + r'/([^/?#]+)/res/(\d+)'
		example:       'https://2ch.org/a/res/12345.html'
		new:           extractor.unported
	},
	Class{
		...site
		name:        '_2chBoardExtractor'
		subcategory: 'board'
		pattern:     base_pattern + '/([^/?#]+)/?\$'
		example:     'https://2ch.org/a/'
		new:         extractor.unported
	},
]
