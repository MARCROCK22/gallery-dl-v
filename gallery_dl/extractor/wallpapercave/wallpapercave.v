// Copyright 2021 David Hoppenbrouwers
// Copyright 2023-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://wallpapercave.com/
module wallpapercave

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:        'WallpapercaveImageExtractor'
		category:    'wallpapercave'
		subcategory: 'image'
		root:        'https://wallpapercave.com'
		pattern:     r'(?:https?://)?(?:www\.)?wallpapercave\.com/'
		example:     'https://wallpapercave.com/w/wp12345'
		new:         extractor.unported
	},
]
