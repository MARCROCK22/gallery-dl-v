// Copyright 2022-2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://catbox.moe/
module catbox

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'catbox'
}

pub const classes = [
	Class{
		...site
		name:          'CatboxAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album_name} ({album_id})']
		archive_fmt:   '{album_id}_{filename}'
		root:          'https://catbox.moe'
		pattern:       r'(?:https?://)?(?:www\.)?catbox\.moe(/c/[^/?#]+)'
		example:       'https://catbox.moe/c/ID'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'CatboxFileExtractor'
		subcategory: 'file'
		archive_fmt: '{filename}'
		pattern:     r'(?:https?://)?(?:files|litter|de)\.catbox\.moe/([^/?#]+)'
		example:     'https://files.catbox.moe/NAME.EXT'
		new:         extractor.unported
	},
]
