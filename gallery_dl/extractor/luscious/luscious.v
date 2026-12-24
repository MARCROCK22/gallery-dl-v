// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://members.luscious.net/
module luscious

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:       'luscious'
	root:           'https://members.luscious.net'
	cookies_domain: '.luscious.net'
}

pub const classes = [
	Class{
		...site
		name:          'LusciousAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album[id]} {album[title]}']
		filename_fmt:  '{category}_{album[id]}_{num:>03}.{extension}'
		archive_fmt:   '{album[id]}_{id}'
		pattern:       r'(?:https?://)?(?:www\.|members\.)?luscious\.net/(?:albums|pictures/c/[^/?#]+/album)/[^/?#]+_(\d+)'
		example:       'https://luscious.net/albums/TITLE_12345/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'LusciousSearchExtractor'
		subcategory: 'search'
		pattern:     r'(?:https?://)?(?:www\.|members\.)?luscious\.net/albums/list/?(?:\?([^#]+))?'
		example:     'https://luscious.net/albums/list/?tagged=TAG'
		new:         extractor.unported
	},
]
