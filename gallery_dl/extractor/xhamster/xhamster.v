// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://xhamster.com/
module xhamster

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?((?:[\w-]+\.)?xhamster(?:\d?\.(?:com|one|desi)|\.porncache\.net))'

// site is what the classes have in common.
const site = Class{
	category: 'xhamster'
}

pub const classes = [
	Class{
		...site
		name:          'XhamsterGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{user[name]}', '{gallery[id]} {gallery[title]}']
		filename_fmt:  '{num:>03}_{id}.{extension}'
		archive_fmt:   '{id}'
		pattern:       base_pattern + '(/photos/gallery/[^/?#]+)'
		example:       'https://xhamster.com/photos/gallery/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'XhamsterUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/users/([^/?#]+)(?:/photos)?/?(?:\$|[?#])'
		example:     'https://xhamster.com/users/USER/photos'
		new:         extractor.unported
	},
]
