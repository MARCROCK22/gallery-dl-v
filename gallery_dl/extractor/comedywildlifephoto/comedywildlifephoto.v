// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.comedywildlifephoto.com/
module comedywildlifephoto

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'ComedywildlifephotoGalleryExtractor'
		category:      'comedywildlifephoto'
		directory_fmt: ['{category}', '{section}', '{title}']
		filename_fmt:  '{num:>03} {filename}.{extension}'
		archive_fmt:   '{section}/{title}/{num}'
		root:          'https://www.comedywildlifephoto.com'
		pattern:       r'(?:https?://)?(?:www\.)?comedywildlifephoto\.com(/gallery/[^/?#]+/[^/?#]+\.php)'
		example:       'https://www.comedywildlifephoto.com/gallery/SECTION/TITLE.php'
		new:           extractor.unported
	},
]
