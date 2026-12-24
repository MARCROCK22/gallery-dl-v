// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cara.app/
module cara

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?cara\.app'

// site is what the classes have in common.
const site = Class{
	category:      'cara'
	directory_fmt: ['{category}', '{name} ({authorId})']
	filename_fmt:  '{date}{title:? //} {num:>02} ({id}).{extension}'
	archive_fmt:   '{file_id}'
	root:          'https://cara.app'
}

pub const classes = [
	Class{
		...site
		name:        'CaraPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/post/([0-9a-f-]{36})'
		example:     'https://cara.app/post/01234567-89ab-cdef-0123-456789abcdef'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CaraUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/([\w-]+)'
		example:     'https://cara.app/USER'
		new:         extractor.unported
	},
]
