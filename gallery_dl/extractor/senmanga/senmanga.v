// Copyright 2016-2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://raw.senmanga.com/
module senmanga

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'SenmangaChapterExtractor'
		category: 'senmanga'
		root:     'https://raw.senmanga.com'
		pattern:  r'(?:https?://)?raw\.senmanga\.com(/[^/?#]+/[^/?#]+)'
		example:  'https://raw.senmanga.com/MANGA/CHAPTER'
		new:      extractor.unported
	},
]
