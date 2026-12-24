// Copyright 2015-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangapark.net/
module mangapark

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?(?:(?:manga|comic|read)park\.(?:com|net|org|me|io|to)|parkmanga\.(?:com|net|org)|mpark\.to)'

// site is what the classes have in common.
const site = Class{
	category: 'mangapark'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangaparkChapterExtractor'
		category: 'mangapark'
		pattern:  base_pattern + r'/(?:title/[^/?#]+/|comic/\d+/[^/?#]+/[^/?#]+-i)(\d+)'
		example:  'https://mangapark.net/title/MANGA/12345-en-ch.01'
		new:      extractor.unported
	},
	Class{
		...site
		name:        'MangaparkMangaExtractor'
		subcategory: 'manga'
		pattern:     base_pattern + r'/(?:title|comic)/(\d+)(?:[/-][^/?#]*)?/?$'
		example:     'https://mangapark.net/title/12345-MANGA'
		new:         extractor.unported
	},
]
