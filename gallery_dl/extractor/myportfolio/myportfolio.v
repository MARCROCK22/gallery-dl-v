// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.myportfolio.com/
module myportfolio

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'MyportfolioGalleryExtractor'
		category:      'myportfolio'
		directory_fmt: ['{category}', '{user}', '{title}']
		filename_fmt:  '{num:>02}.{extension}'
		archive_fmt:   '{user}_{filename}'
		pattern:       r'(?:myportfolio:(?:https?://)?([^/]+)|(?:https?://)?(?!cdn\.)([\w-]+\.myportfolio\.com))(/[^/?#]+)?'
		example:       'https://USER.myportfolio.com/TITLE'
		new:           extractor.unported
	},
]
