// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for http://www.keenspot.com/
module keenspot

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'KeenspotComicExtractor'
		category:      'keenspot'
		subcategory:   'comic'
		directory_fmt: ['{category}', '{comic}']
		archive_fmt:   '{comic}_{filename}'
		pattern:       r'(?:https?://)?(?!www\.|forums\.)([\w-]+)\.keenspot\.com(/.+)?'
		example:       'http://COMIC.keenspot.com/'
		new:           extractor.unported
	},
]
