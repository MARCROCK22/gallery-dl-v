// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://yourlesbians.com/
module yourlesbians

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'YourlesbiansAlbumExtractor'
		category:      'yourlesbians'
		subcategory:   'album'
		directory_fmt: ['{category}', '{title}']
		filename_fmt:  '{num:>03} {filename}.{extension}'
		archive_fmt:   '{title}/{num}'
		root:          'https://yourlesbians.com'
		pattern:       r'(?:https?://)?(?:www\.)?yourlesbians\.com(/album/([^/?#]+)/?)'
		example:       'https://yourlesbians.com/album/SLUG/'
		new:           extractor.unported
	},
]
