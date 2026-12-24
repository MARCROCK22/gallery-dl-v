// Copyright 2016-2017 Leonardo Taccari
// Copyright 2017-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.slideshare.net/
module slideshare

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'SlidesharePresentationExtractor'
		category:      'slideshare'
		subcategory:   'presentation'
		directory_fmt: ['{category}', '{user}']
		filename_fmt:  '{presentation}-{num:>02}.{extension}'
		archive_fmt:   '{presentation}_{num}'
		pattern:       r'(?:https?://)?(?:www\.)?slideshare\.net/(?:mobile/)?([^/?#]+)/([^/?#]+)'
		example:       'https://www.slideshare.net/USER/PRESENTATION'
		new:           extractor.unported
	},
]
