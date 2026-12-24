// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://bbc.co.uk/
module bbc

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?bbc\.co\.uk(/programmes/'

// site is what the classes have in common.
const site = Class{
	category: 'bbc'
	root:     'https://www.bbc.co.uk'
}

pub const classes = [
	Class{
		...site
		name:          'BbcGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{path:I}']
		filename_fmt:  '{num:>02}.{extension}'
		archive_fmt:   '{programme}_{num}'
		pattern:       base_pattern + '[^/?#]+(?!/galleries)(?:/[^/?#]+)?)\$'
		example:       'https://www.bbc.co.uk/programmes/PATH'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'BbcProgrammeExtractor'
		subcategory: 'programme'
		pattern:     base_pattern + r'[^/?#]+/galleries)(?:/?\?page=(\d+))?'
		example:     'https://www.bbc.co.uk/programmes/ID/galleries'
		new:         extractor.unported
	},
]
