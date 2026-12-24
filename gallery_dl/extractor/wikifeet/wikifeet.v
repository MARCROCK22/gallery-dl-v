// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.wikifeet.com/
module wikifeet

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'WikifeetGalleryExtractor'
		category:      'wikifeet'
		directory_fmt: ['{category}', '{celebrity}']
		filename_fmt:  '{category}_{celeb}_{pid}.{extension}'
		archive_fmt:   '{type}_{celeb}_{pid}'
		pattern:       r'(?:https?://)(?:(?:www\.)?wikifeetx?|men\.wikifeet)\.com/([^/?#]+)'
		example:       'https://www.wikifeet.com/CELEB'
		new:           extractor.unported
	},
]
