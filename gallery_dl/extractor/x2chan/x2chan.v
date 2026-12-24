// Copyright 2017-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.2chan.net/
module x2chan

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          '_2chanThreadExtractor'
		category:      '2chan'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board_name}', '{thread}']
		filename_fmt:  '{tim}.{extension}'
		archive_fmt:   '{board}_{thread}_{tim}'
		pattern:       r'(?:https?://)?([\w-]+)\.2chan\.net/([^/?#]+)/res/(\d+)'
		example:       'https://dec.2chan.net/12/res/12345.htm'
		new:           extractor.unported
	},
]
