// Copyright 2020-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hiperdex.com/
module hiperdex

import gallery_dl.extractor { Class }

const base_pattern = r'((?:https?://)?(?:www\.)?(?:1st)?hiper(?:dex|toon)\d?\.(?:com|net|info|top))'

// site is what the classes have in common.
const site = Class{
	category: 'hiperdex'
	root:     'https://hiperdex.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'HiperdexChapterExtractor'
		category: 'hiperdex'
		root:     'https://hiperdex.com'
		pattern:  base_pattern + '(/mangas?/([^/?#]+)/([^/?#]+))'
		example:  'https://hiperdex.com/manga/MANGA/CHAPTER/'
		new:      extractor.unported
	},
	Class{
		...site
		name:             'HiperdexMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'HiperdexChapterExtractor'
		pattern:          base_pattern + '(/mangas?/([^/?#]+))/?\$'
		example:          'https://hiperdex.com/manga/MANGA/'
		new:              extractor.unported
	},
	Class{
		...site
		name:         'HiperdexArtistExtractor'
		subcategory:  'artist'
		chapterclass: 'HiperdexMangaExtractor'
		reverse:      false
		pattern:      base_pattern + '(/manga-a(?:rtist|uthor)/(?:[^/?#]+))'
		example:      'https://hiperdex.com/manga-artist/NAME/'
		new:          extractor.unported
	},
]
