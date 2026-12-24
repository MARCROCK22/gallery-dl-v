// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://goonbox.cr/
module goonbox

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?goonbox\.cr'

// site is what the classes have in common.
const site = Class{
	category:      'goonbox'
	directory_fmt: ['{category}', "{album[title]|''}{album[encoded_id]:? (/)/}"]
	filename_fmt:  '{num:?/ />03}{filename} ({encoded_id}).{extension}'
	archive_fmt:   '{encoded_id}'
	root:          'https://goonbox.cr'
}

pub const classes = [
	Class{
		...site
		name:        'GoonboxImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + '/img/([^/?#]+)'
		example:     'https://goonbox.cr/img/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'GoonboxAlbumExtractor'
		subcategory: 'album'
		pattern:     base_pattern + '/a/([^/?#]+)'
		example:     'https://goonbox.cr/a/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'GoonboxUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user[username]}']
		pattern:       base_pattern + '/u/([^/?#]+)'
		example:       'https://goonbox.cr/u/USER'
		new:           extractor.unported
	},
]
