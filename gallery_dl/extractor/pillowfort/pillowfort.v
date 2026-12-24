// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.pillowfort.social/
module pillowfort

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?www\.pillowfort\.social'

// site is what the classes have in common.
const site = Class{
	category:       'pillowfort'
	directory_fmt:  ['{category}', '{username}']
	filename_fmt:   '{post_id} {title|original_post[title]:?/ /}{num:>02}.{extension}'
	archive_fmt:    '{id}'
	root:           'https://www.pillowfort.social'
	cookies_domain: 'www.pillowfort.social'
}

pub const classes = [
	Class{
		...site
		name:        'PillowfortPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/posts/(\d+)'
		example:     'https://www.pillowfort.social/posts/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PillowfortUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?!posts/)([^/?#]+(?:/tagged/[^/?#]+)?)'
		example:     'https://www.pillowfort.social/USER'
		new:         extractor.unported
	},
]
