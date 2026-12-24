// Copyright 2017-2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://warosu.org/
module warosu

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'WarosuThreadExtractor'
		category:      'warosu'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{board}', '{thread} - {title}']
		filename_fmt:  '{tim} {filename}.{extension}'
		archive_fmt:   '{board}_{thread}_{tim}'
		root:          'https://warosu.org'
		pattern:       r'(?:https?://)?(?:www\.)?warosu\.org/([^/]+)/thread/(\d+)'
		example:       'https://warosu.org/a/thread/12345'
		new:           extractor.unported
	},
]
