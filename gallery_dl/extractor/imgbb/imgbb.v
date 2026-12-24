// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imgbb.com/
module imgbb

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:       'imgbb'
	directory_fmt:  ['{category}', '{user[name]:?//}{user[id]:? (/)/}', '{album[title]} ({album[id]})']
	filename_fmt:   '{title} ({id}).{extension}'
	archive_fmt:    '{user[id]} {id}'
	root:           'https://ibb.co'
	cookies_domain: '.imgbb.com'
}

pub const classes = [
	Class{
		...site
		name:        'ImgbbAlbumExtractor'
		subcategory: 'album'
		pattern:     r'(?:https?://)?ibb\.co/album/([^/?#]+)/?(?:\?([^#]+))?'
		example:     'https://ibb.co/album/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgbbImageExtractor'
		subcategory: 'image'
		pattern:     r'(?:https?://)?ibb\.co/([^/?#]+)'
		example:     'https://ibb.co/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'ImgbbUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user[name]} ({user[id]})']
		pattern:       r'(?:https?://)?([\w-]+)\.imgbb\.com/?(?:\?([^#]+))?'
		example:       'https://USER.imgbb.com'
		new:           extractor.unported
	},
]
