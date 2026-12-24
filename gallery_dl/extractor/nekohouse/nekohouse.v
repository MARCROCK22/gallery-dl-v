// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://nekohouse.su/
module nekohouse

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?nekohouse\.su'

// site is what the classes have in common.
const site = Class{
	category: 'nekohouse'
	root:     'https://nekohouse.su'
}

pub const classes = [
	Class{
		...site
		name:          'NekohousePostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{service}', '{username} ({user_id})',
			'{post_id} {date} {title[b:230]}']
		filename_fmt:  '{num:>02} {id|filename}.{extension}'
		archive_fmt:   '{service}_{user_id}_{post_id}_{hash}'
		pattern:       base_pattern + '/([^/?#]+)/user/([^/?#]+)/post/([^/?#]+)'
		example:       'https://nekohouse.su/SERVICE/user/12345/post/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'NekohouseUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/([^/?#]+)/user/([^/?#]+)/?(?:\?([^#]+))?(?:$|\?|#)'
		example:     'https://nekohouse.su/SERVICE/user/12345'
		new:         extractor.unported
	},
]
