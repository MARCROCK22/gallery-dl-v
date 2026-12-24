// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://ww2.mangafreak.me/
module mangafreak

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:ww[\dw]\.)?mangafreak\.me'

// site is what the classes have in common.
const site = Class{
	category: 'mangafreak'
	root:     'https://ww2.mangafreak.me'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangafreakChapterExtractor'
		category: 'mangafreak'
		root:     'https://ww2.mangafreak.me'
		pattern:  base_pattern + r'(/Read1_([^/?#]+)_((\d+)([a-z])?))'
		example:  'https://ww2.mangafreak.me/Read1_Onepunch_Man_1'
		new:      extractor.unported
	},
	Class{
		...site
		name:             'MangafreakMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangafreakChapterExtractor'
		pattern:          base_pattern + '(/Manga/([^/?#]+))'
		example:          'https://ww2.mangafreak.me/Manga/Onepunch_Man'
		new:              extractor.unported
	},
]
