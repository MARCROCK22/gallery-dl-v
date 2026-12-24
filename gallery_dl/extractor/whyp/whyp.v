// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://whyp.it/
module whyp

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?whyp\.it'

// site is what the classes have in common.
const site = Class{
	category:      'whyp'
	directory_fmt: ['{category}', '{user[username]} ({user[id]})']
	filename_fmt:  '{id} {title}.{extension}'
	archive_fmt:   '{id}'
	root:          'https://whyp.it'
}

pub const classes = [
	Class{
		...site
		name:        'WhypAudioExtractor'
		subcategory: 'audio'
		pattern:     base_pattern + r'/tracks/(\d+)(?:/[^/?#]+)?/?(?:\?([^#]+))?'
		example:     'https://whyp.it/tracks/12345/SLUG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'WhypUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/users/(\d+)(?:/[^/?#]+)?/?(?:\?([^#]+))?'
		example:     'https://whyp.it/users/123/NAME'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'WhypCollectionExtractor'
		subcategory: 'collection'
		pattern:     base_pattern + r'/collections/(\d+)(?:/[^/?#]+)?/?(?:\?([^#]+))?'
		example:     'https://whyp.it/collections/123/NAME'
		new:         extractor.unported
	},
]
