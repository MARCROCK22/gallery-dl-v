// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://4archive.org/
module x4archive

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: '4archive'
	root:     'https://4archive.org'
}

pub const classes = [
	Class{
		...site
		name:          '_4archiveThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} {title}']
		filename_fmt:  '{no} {filename}.{extension}'
		archive_fmt:   '{board}_{thread}_{no}'
		referer:       false
		pattern:       r'(?:https?://)?4archive\.org/board/([^/?#]+)/thread/(\d+)'
		example:       'https://4archive.org/board/a/thread/12345/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        '_4archiveBoardExtractor'
		subcategory: 'board'
		pattern:     r'(?:https?://)?4archive\.org/board/([^/?#]+)(?:/(\d+))?/?$'
		example:     'https://4archive.org/board/a/'
		new:         extractor.unported
	},
]
