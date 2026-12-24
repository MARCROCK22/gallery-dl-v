// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://picarto.tv/
module picarto

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'PicartoGalleryExtractor'
		category:      'picarto'
		directory_fmt: ['{category}', '{channel[name]}']
		filename_fmt:  '{id} {title}.{extension}'
		archive_fmt:   '{id}'
		root:          'https://picarto.tv'
		pattern:       r'(?:https?://)?picarto\.tv/([^/?#]+)/gallery'
		example:       'https://picarto.tv/USER/gallery/TITLE/'
		new:           extractor.unported
	},
]
