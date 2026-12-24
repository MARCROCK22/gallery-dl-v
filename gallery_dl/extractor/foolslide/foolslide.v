// Copyright 2016-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for FoOlSlide based sites
module foolslide

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('foolslide', [])

// site is what the classes have in common.
const site = Class{
	basecategory: 'foolslide'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'FoolslideChapterExtractor'
		subcategory:   'chapter'
		directory_fmt: ['{category}', '{manga}', '{chapter_string}']
		filename_fmt:  '{manga}_c{chapter:>03}{chapter_minor:?//}_{page:>03}.{extension}'
		archive_fmt:   '{id}'
		pattern:       r'(/read/[^/?#]+/[a-z-]+/\d+/\d+(?:/\d+)?)'
		example:       'https://read.powermanga.org/read/MANGA/en/0/123/'
		new:           extractor.unported
	},
	Class{
		...extractor.manga_class
		name:         'FoolslideMangaExtractor'
		basecategory: 'foolslide'
		family:       family
		pattern:      '(/series/[^/?#]+)'
		example:      'https://read.powermanga.org/series/MANGA/'
		new:          extractor.unported
	},
]
