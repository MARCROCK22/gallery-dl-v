// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.imdb.com/
module imdb

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?imdb\.com'

// site is what the classes have in common.
const site = Class{
	category: 'imdb'
	root:     'https://www.imdb.com'
}

pub const classes = [
	Class{
		...site
		name:          'ImdbNameImagesExtractor'
		subcategory:   'name-images'
		directory_fmt: ['{category}', '{name}', 'Photos']
		filename_fmt:  '{num:>03}{titles:J - /? //} ({id}).{extension}'
		archive_fmt:   '{name}.{id}'
		pattern:       base_pattern + r'/name/(nm\d+)/mediaviewer'
		example:       'https://www.imdb.com/name/nm012345/mediaviewer/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ImdbTitleImagesExtractor'
		subcategory:   'title-images'
		directory_fmt: ['{category}', '{title}', 'Photos']
		filename_fmt:  '{num:>03}{names:J - /? //} ({id}).{extension}'
		archive_fmt:   '{title}.{id}'
		pattern:       base_pattern + r'/title/(tt\d+)/mediaviewer'
		example:       'https://www.imdb.com/title/tt012345/mediaviewer/'
		new:           extractor.unported
	},
]
