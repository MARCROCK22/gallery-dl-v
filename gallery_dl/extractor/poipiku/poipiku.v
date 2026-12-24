// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://poipiku.com/
module poipiku

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?poipiku\.com'

// site is what the classes have in common.
const site = Class{
	category:         'poipiku'
	directory_fmt:    ['{category}', '{user_id} {user_name}']
	filename_fmt:     '{post_id}_{num}.{extension}'
	archive_fmt:      '{post_id}_{num}'
	root:             'https://poipiku.com'
	cookies_domain:   'poipiku.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'PoipikuUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?:IllustListPcV\.jsp\?PG=(\d+)&ID=)?(\d+)/?(?:$|[?&#])'
		example:     'https://poipiku.com/12345/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PoipikuPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(\d+)/(\d+)'
		example:     'https://poipiku.com/12345/12345.html'
		new:         extractor.unported
	},
]
