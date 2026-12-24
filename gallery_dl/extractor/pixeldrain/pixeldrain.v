// Copyright 2023-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://pixeldrain.com/
module pixeldrain

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?pixeldrain\.com'

// site is what the classes have in common.
const site = Class{
	category:    'pixeldrain'
	archive_fmt: '{id}'
	root:        'https://pixeldrain.com'
}

pub const classes = [
	Class{
		...site
		name:         'PixeldrainFileExtractor'
		subcategory:  'file'
		filename_fmt: '{filename[:230]} ({id}).{extension}'
		pattern:      base_pattern + r'/(?:u|api/file)/(\w+)'
		example:      'https://pixeldrain.com/u/abcdefgh'
		new:          extractor.unported
	},
	Class{
		...site
		name:          'PixeldrainAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album[date]:%Y-%m-%d} {album[title]} ({album[id]})']
		filename_fmt:  '{num:>03} {filename[:230]} ({id}).{extension}'
		pattern:       base_pattern + r'/(?:l|api/list)/(\w+)(?:#item=(\d+))?'
		example:       'https://pixeldrain.com/l/abcdefgh'
		new:           extractor.unported
	},
	Class{
		...site
		name:         'PixeldrainFolderExtractor'
		subcategory:  'folder'
		filename_fmt: '{filename[:230]}.{extension}'
		archive_fmt:  '{path}_{num}'
		pattern:      base_pattern + '/(?:d|api/filesystem)/([^?]+)'
		example:      'https://pixeldrain.com/d/abcdefgh'
		new:          extractor.unported
	},
]
