// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.slickpic.com/
module slickpic

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?([\w-]+)\.slickpic\.com'

// site is what the classes have in common.
const site = Class{
	category: 'slickpic'
}

pub const classes = [
	Class{
		...site
		name:          'SlickpicAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{user[name]}', '{album[id]} {album[title]}']
		filename_fmt:  '{num:>03}_{id}{title:?_//}.{extension}'
		archive_fmt:   '{id}'
		pattern:       base_pattern + '/albums/([^/?#]+)'
		example:       'https://USER.slickpic.com/albums/TITLE/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'SlickpicUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '(?:/gallery)?/?(?:\$|[?#])'
		example:     'https://USER.slickpic.com/'
		new:         extractor.unported
	},
]
