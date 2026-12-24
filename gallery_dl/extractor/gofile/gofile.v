// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://gofile.io/
module gofile

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'GofileFolderExtractor'
		category:      'gofile'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{name} ({code})']
		archive_fmt:   '{id}'
		root:          'https://gofile.io'
		pattern:       r'(?:https?://)?(?:www\.)?gofile\.io/d/([^/?#]+)'
		example:       'https://gofile.io/d/ID'
		new:           extractor.unported
	},
]
