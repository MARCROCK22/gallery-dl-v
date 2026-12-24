// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.mangoxo.com/
module mangoxo

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:       'mangoxo'
	root:           'https://www.mangoxo.com'
	cookies_domain: 'www.mangoxo.com'
}

pub const classes = [
	Class{
		...site
		name:          'MangoxoAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{channel[name]}', '{album[name]}']
		filename_fmt:  '{album[id]}_{num:>03}.{extension}'
		archive_fmt:   '{album[id]}_{num}'
		pattern:       r'(?:https?://)?(?:www\.)?mangoxo\.com/album/(\w+)'
		example:       'https://www.mangoxo.com/album/ID'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'MangoxoChannelExtractor'
		subcategory: 'channel'
		pattern:     r'(?:https?://)?(?:www\.)?mangoxo\.com/(\w+)/album'
		example:     'https://www.mangoxo.com/USER/album'
		new:         extractor.unported
	},
]
