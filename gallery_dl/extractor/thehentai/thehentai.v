// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://thehentai.net/
module thehentai

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?((?:en\.|www\.)?thehentai\.net)'

// site is what the classes have in common.
const site = Class{
	category: 'thehentai'
	root:     'https://thehentai.net'
}

pub const classes = [
	Class{
		...site
		name:          'ThehentaiGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{title}']
		filename_fmt:  '{num:>03}.{extension}'
		archive_fmt:   '{slug}_{num}'
		pattern:       base_pattern + '/(?!tag/|category/)([^/?#]+)'
		example:       'https://thehentai.net/TITLE'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ThehentaiTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'(/(?:tag|category)/[^/?#]+)(?:/page/(\d+))?'
		example:     'https://thehentai.net/tag/TAG'
		new:         extractor.unported
	},
]
