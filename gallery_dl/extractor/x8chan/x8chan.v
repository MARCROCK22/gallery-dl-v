// Copyright 2022-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://8chan.moe/
module x8chan

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?8chan\.(moe|se|cc)'

// site is what the classes have in common.
const site = Class{
	category: '8chan'
	root:     'https://8chan.moe'
}

pub const classes = [
	Class{
		...site
		name:          '_8chanThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{boardUri}', '{threadId} {subject[:50]}']
		filename_fmt:  '{postId}{num:?-//} {filename[:200]}.{extension}'
		archive_fmt:   '{boardUri}_{postId}_{num}'
		pattern:       base_pattern + r'/([^/?#]+)/(?:res|last)/(\d+)'
		example:       'https://8chan.moe/a/res/12345.html'
		new:           extractor.unported
	},
	Class{
		...site
		name:        '_8chanBoardExtractor'
		subcategory: 'board'
		pattern:     base_pattern + r'/([^/?#]+)/(?:(\d+)\.html)?$'
		example:     'https://8chan.moe/a/'
		new:         extractor.unported
	},
]
