// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractor for https://telegra.ph/
module telegraph

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'TelegraphGalleryExtractor'
		category:      'telegraph'
		directory_fmt: ['{category}', '{slug}']
		filename_fmt:  '{num_formatted}_{filename}.{extension}'
		archive_fmt:   '{slug}_{num}'
		root:          'https://telegra.ph'
		pattern:       r'(?:https?://)(?:www\.)??telegra\.ph(/[^/?#]+)'
		example:       'https://telegra.ph/TITLE'
		new:           extractor.unported
	},
]
