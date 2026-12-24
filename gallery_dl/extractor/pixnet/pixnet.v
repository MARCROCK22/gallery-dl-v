// Copyright 2016-2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.pixnet.net/
module pixnet

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?!www\.)([\w-]+)\.pixnet.net'

// site is what the classes have in common.
const site = Class{
	category:     'pixnet'
	filename_fmt: '{num:>03}_{id}.{extension}'
	archive_fmt:  '{id}'
}

pub const classes = [
	Class{
		...site
		name:          'PixnetImageExtractor'
		subcategory:   'image'
		directory_fmt: ['{category}', '{blog}']
		filename_fmt:  '{id}.{extension}'
		pattern:       base_pattern + r'/album/photo/(\d+)'
		example:       'https://USER.pixnet.net/album/photo/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PixnetSetExtractor'
		subcategory:   'set'
		directory_fmt: ['{category}', '{blog}', '{folder_id} {folder_title}', '{set_id} {set_title}']
		pattern:       base_pattern + r'/album/set/(\d+)'
		example:       'https://USER.pixnet.net/album/set/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'PixnetFolderExtractor'
		subcategory: 'folder'
		pattern:     base_pattern + r'/album/folder/(\d+)'
		example:     'https://USER.pixnet.net/album/folder/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PixnetUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '()(?:/blog|/album(?:/list)?)?/?(?:\$|[?#])'
		example:     'https://USER.pixnet.net/'
		new:         extractor.unported
	},
]
