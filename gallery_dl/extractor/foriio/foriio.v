// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://foriio.com/
module foriio

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?fori(?:io\.com|\.io)'

// site is what the classes have in common.
const site = Class{
	category: 'foriio'
	root:     'https://foriio.com'
}

pub const classes = [
	Class{
		...site
		name:          'ForiioWorkExtractor'
		subcategory:   'work'
		directory_fmt: ['{category}', '{author[screen_name]} ({author[id]})',
			'{date:%Y-%m-%d} {title[b:230]} ({work_id})']
		filename_fmt:  '{num:>02} {file_id}.{extension}'
		archive_fmt:   '{work_id}/{file_id}/{num}'
		pattern:       base_pattern + r'/works/(\d+)'
		example:       'https://www.foriio.com/works/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ForiioUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?!works/)([^/?#]+)'
		example:     'https://foriio.com/USER'
		new:         extractor.unported
	},
]
