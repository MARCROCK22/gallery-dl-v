// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.mangatown.com/
module mangatown

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?mangatown\.com'

// site is what the classes have in common.
const site = Class{
	category: 'mangatown'
	root:     'https://www.mangatown.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangatownChapterExtractor'
		category: 'mangatown'
		root:     'https://www.mangatown.com'
		pattern:  base_pattern + r'(/manga/[^/?#]+(?:/v0*(\d+))?/c(\d+[^/?#]*))'
		example:  'https://www.mangatown.com/manga/TITLE/c001/1.html'
		new:      extractor.unported
	},
	Class{
		...site
		name:             'MangatownMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangatownChapterExtractor'
		pattern:          base_pattern + '(/manga/[^/?#]+)'
		example:          'https://www.mangatown.com/manga/TITLE'
		new:              extractor.unported
	},
]
