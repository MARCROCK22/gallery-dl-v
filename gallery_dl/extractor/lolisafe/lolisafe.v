// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for lolisafe/chibisafe instances
module lolisafe

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('lolisafe', [])

pub const classes = [
	Class{
		name:          'LolisafeAlbumExtractor'
		subcategory:   'album'
		basecategory:  'lolisafe'
		directory_fmt: ['{category}', '{album_name} ({album_id})']
		archive_fmt:   '{album_id}_{id}'
		family:        family
		pattern:       '/a/([^/?#]+)'
		example:       'https://xbunkr.com/a/ID'
		new:           extractor.unported
	},
]
