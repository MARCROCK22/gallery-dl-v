// Copyright 2015-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://dynasty-scans.com/
module dynastyscans

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?dynasty-scans\.com'

// site is what the classes have in common.
const site = Class{
	category:      'dynastyscans'
	directory_fmt: ['{category}', 'Images']
	filename_fmt:  '{image_id}.{extension}'
	archive_fmt:   'i_{image_id}'
	root:          'https://dynasty-scans.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'DynastyscansChapterExtractor'
		category: 'dynastyscans'
		root:     'https://dynasty-scans.com'
		pattern:  base_pattern + '(/chapters/[^/?#]+)'
		example:  'https://dynasty-scans.com/chapters/NAME'
		new:      extractor.unported
	},
	Class{
		...extractor.manga_class
		name:         'DynastyscansMangaExtractor'
		category:     'dynastyscans'
		root:         'https://dynasty-scans.com'
		chapterclass: 'DynastyscansChapterExtractor'
		reverse:      false
		pattern:      base_pattern + '(/series/[^/?#]+)'
		example:      'https://dynasty-scans.com/series/NAME'
		new:          extractor.unported
	},
	Class{
		...site
		name:        'DynastyscansSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/images/?(?:\?([^#]+))?$'
		example:     'https://dynasty-scans.com/images?QUERY'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'DynastyscansImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/images/(\d+)'
		example:     'https://dynasty-scans.com/images/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'DynastyscansAnthologyExtractor'
		subcategory: 'anthology'
		pattern:     base_pattern + '/anthologies/([^/?#]+)'
		example:     'https://dynasty-scans.com/anthologies/TITLE'
		new:         extractor.unported
	},
]
