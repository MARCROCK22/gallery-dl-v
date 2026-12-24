// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://lightroom.adobe.com/
module lightroom

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'LightroomGalleryExtractor'
		category:      'lightroom'
		directory_fmt: ['{category}', '{user}', '{title}']
		filename_fmt:  '{num:>04}_{id}.{extension}'
		archive_fmt:   '{id}'
		pattern:       r'(?:https?://)?lightroom\.adobe\.com/shares/([0-9a-f]+)'
		example:       'https://lightroom.adobe.com/shares/0123456789abcdef'
		new:           extractor.unported
	},
]
