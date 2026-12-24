// Copyright 2018-2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://piczel.tv/
module piczel

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?piczel\.tv'

// site is what the classes have in common.
const site = Class{
	category:      'piczel'
	directory_fmt: ['{category}', '{user[username]}']
	filename_fmt:  '{category}_{id}_{title}_{num:>02}.{extension}'
	archive_fmt:   '{id}_{num}'
	root:          'https://piczel.tv'
}

pub const classes = [
	Class{
		...site
		name:        'PiczelUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/gallery/([^/?#]+)/?\$'
		example:     'https://piczel.tv/gallery/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'PiczelFolderExtractor'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{user[username]}', '{folder[name]}']
		archive_fmt:   'f{folder[id]}_{id}_{num}'
		pattern:       base_pattern + r'/gallery/(?!image/)[^/?#]+/(\d+)'
		example:       'https://piczel.tv/gallery/USER/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'PiczelImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/gallery/image/(\d+)'
		example:     'https://piczel.tv/gallery/image/12345'
		new:         extractor.unported
	},
]
