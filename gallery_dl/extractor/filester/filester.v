// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://filester.me/
module filester

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?filester\.me'

// site is what the classes have in common.
const site = Class{
	category:    'filester'
	archive_fmt: '{id}'
	root:        'https://filester.me'
}

pub const classes = [
	Class{
		...site
		name:         'FilesterFileExtractor'
		subcategory:  'file'
		filename_fmt: '{id} {filename}.{extension}'
		pattern:      base_pattern + '/d/([^/?#]+)'
		example:      'https://filester.me/d/ID'
		new:          extractor.unported
	},
	Class{
		...site
		name:          'FilesterFolderExtractor'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{folder_name} ({folder_id})']
		filename_fmt:  '{num:>03} {id} {filename}.{extension}'
		pattern:       base_pattern + '/f/([^/?#]+)'
		example:       'https://filester.me/f/ID'
		new:           extractor.unported
	},
]
