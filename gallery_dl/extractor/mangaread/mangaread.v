// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangaread.org/
module mangaread

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'mangaread'
	root:     'https://www.mangaread.org'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangareadChapterExtractor'
		category: 'mangaread'
		root:     'https://www.mangaread.org'
		pattern:  r'(?:https?://)?(?:www\.)?mangaread\.org(/manga/[^/?#]+/[^/?#]+)'
		example:  'https://www.mangaread.org/manga/MANGA/chapter-01/'
		new:      extractor.unported
	},
	Class{
		...site
		name:             'MangareadMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangareadChapterExtractor'
		pattern:          r'(?:https?://)?(?:www\.)?mangaread\.org(/manga/[^/?#]+)/?$'
		example:          'https://www.mangaread.org/manga/MANGA'
		new:              extractor.unported
	},
]
