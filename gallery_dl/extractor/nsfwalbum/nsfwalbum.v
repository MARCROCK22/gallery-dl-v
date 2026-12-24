// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://nsfwalbum.com/
module nsfwalbum

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'NsfwalbumAlbumExtractor'
		category:      'nsfwalbum'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album_id} {title}']
		filename_fmt:  '{album_id}_{num:>03}_{id}.{extension}'
		archive_fmt:   '{id}'
		root:          'https://nsfwalbum.com'
		referer:       false
		pattern:       r'(?:https?://)?(?:www\.)?nsfwalbum\.com(/album/(\d+))'
		example:       'https://nsfwalbum.com/album/12345'
		new:           extractor.unported
	},
]
