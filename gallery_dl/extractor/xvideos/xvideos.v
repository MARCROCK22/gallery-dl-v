// Copyright 2017-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.xvideos.com/
module xvideos

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?xvideos\.com/(?:profiles|(?:amateur-|model-)?channels)'

// site is what the classes have in common.
const site = Class{
	category: 'xvideos'
	root:     'https://www.xvideos.com'
}

pub const classes = [
	Class{
		...site
		name:          'XvideosGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{user[name]}', '{gallery[id]} {gallery[title]}']
		filename_fmt:  '{category}_{gallery[id]}_{num:>03}.{extension}'
		archive_fmt:   '{gallery[id]}_{num}'
		pattern:       base_pattern + r'/([^/?#]+)/photos/(\d+)'
		example:       'https://www.xvideos.com/profiles/USER/photos/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:             'XvideosUserExtractor'
		subcategory:      'user'
		categorytransfer: true
		pattern:          base_pattern + '/([^/?#]+)/?(?:#.*)?\$'
		example:          'https://www.xvideos.com/profiles/USER'
		new:              extractor.unported
	},
]
