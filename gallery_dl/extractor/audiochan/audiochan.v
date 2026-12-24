// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://audiochan.com/
module audiochan

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?audiochan\.com'

// site is what the classes have in common.
const site = Class{
	category:      'audiochan'
	directory_fmt: ['{category}', '{user[display_name]}']
	filename_fmt:  '{title} ({slug}).{extension}'
	archive_fmt:   '{audioFile[id]}'
	root:          'https://audiochan.com'
}

pub const classes = [
	Class{
		...site
		name:        'AudiochanAudioExtractor'
		subcategory: 'audio'
		pattern:     base_pattern + '/a/([^/?#]+)'
		example:     'https://audiochan.com/a/SLUG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'AudiochanUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/u/([^/?#]+)'
		example:     'https://audiochan.com/u/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'AudiochanCollectionExtractor'
		subcategory: 'collection'
		pattern:     base_pattern + '/c/([^/?#]+)'
		example:     'https://audiochan.com/c/SLUG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'AudiochanSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search/?\?([^#]+)'
		example:     'https://audiochan.com/search?q=QUERY'
		new:         extractor.unported
	},
]
