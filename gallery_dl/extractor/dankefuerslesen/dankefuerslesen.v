// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://danke.moe/
module dankefuerslesen

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?danke\.moe'

// site is what the classes have in common.
const site = Class{
	category: 'dankefuerslesen'
	root:     'https://danke.moe'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'DankefuerslesenChapterExtractor'
		category: 'dankefuerslesen'
		root:     'https://danke.moe'
		pattern:  base_pattern + r'/read(?:er)?/(?:manga|series)/([\w-]+)/([\w-]+)'
		example:  'https://danke.moe/read/manga/TITLE/123/1/'
		new:      extractor.unported
	},
	Class{
		...site
		name:             'DankefuerslesenMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'DankefuerslesenChapterExtractor'
		reverse:          false
		pattern:          base_pattern + r'/read(?:er)?/(?:manga|series)/([\w-]+)'
		example:          'https://danke.moe/read/manga/TITLE/'
		new:              extractor.unported
	},
]
