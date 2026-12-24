// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tcbscans.me/
module tcbscans

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:tcb(?:-backup\.bihar-mirchi|scans)|onepiecechapters)\.(?:com|me)'

// site is what the classes have in common.
const site = Class{
	category: 'tcbscans'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'TcbscansChapterExtractor'
		category: 'tcbscans'
		pattern:  base_pattern + r'(/chapters/\d+/[^/?#]+)'
		example:  'https://tcbscans.me/chapters/12345/MANGA-chapter-123'
		new:      extractor.unported
	},
	Class{
		...extractor.manga_class
		name:         'TcbscansMangaExtractor'
		category:     'tcbscans'
		chapterclass: 'TcbscansChapterExtractor'
		pattern:      base_pattern + r'(/mangas/\d+/[^/?#]+)'
		example:      'https://tcbscans.me/mangas/123/MANGA'
		new:          extractor.unported
	},
]
