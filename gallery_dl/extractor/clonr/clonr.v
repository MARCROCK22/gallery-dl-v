// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://clonr.co/
module clonr

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'ClonrFolderExtractor'
		category:      'clonr'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{name} ({id})']
		filename_fmt:  '{num:?/ />02}{filename}.{extension}'
		archive_fmt:   '{id}_{num}'
		root:          'https://clonr.co'
		pattern:       r'(?:https?://)?(?:www\.)?clonr\.co/([^/?#]+)'
		example:       'https://clonr.co/ID'
		new:           extractor.unported
	},
]
