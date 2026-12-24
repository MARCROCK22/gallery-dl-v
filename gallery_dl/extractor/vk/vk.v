// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://vk.com/
module vk

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https://)?(?:www\.|m\.)?vk\.com'

// site is what the classes have in common.
const site = Class{
	category:         'vk'
	filename_fmt:     '{id}.{extension}'
	archive_fmt:      '{user[id]}_{id}'
	root:             'https://vk.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'VkPhotosExtractor'
		subcategory:   'photos'
		directory_fmt: ['{category}', '{user[name]|user[id]}']
		pattern:       base_pattern + r'/(?:(?:albums|photos|id)(-?\d+)|(?!(?:album|tag|wall)-?\d+_?)([^/?#]+))'
		example:       'https://vk.com/id12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'VkAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{user[id]}', '{album[id]}']
		pattern:       base_pattern + r'/album(-?\d+)_(\d+)$'
		example:       'https://vk.com/album12345_00'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'VkTaggedExtractor'
		subcategory:   'tagged'
		directory_fmt: ['{category}', '{user[id]}', 'tags']
		pattern:       base_pattern + r'/tag(-?\d+)$'
		example:       'https://vk.com/tag12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'VkWallPostExtractor'
		subcategory:   'wall-post'
		directory_fmt: ['{category}', '{user[id]}', 'wall']
		filename_fmt:  '{wall[id]}_{num}.{extension}'
		pattern:       base_pattern + r'/wall(-?\d+)_(\d+)'
		example:       'https://vk.com/wall12345_123'
		new:           extractor.unported
	},
]
