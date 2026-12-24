// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://everia.club
module everia

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?everia\.club'

// site is what the classes have in common.
const site = Class{
	category: 'everia'
	root:     'https://everia.club'
}

pub const classes = [
	Class{
		...site
		name:          'EveriaPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{title}']
		archive_fmt:   '{post_url}_{num}'
		pattern:       base_pattern + r'(/\d{4}/\d{2}/\d{2}/[^/?#]+)'
		example:       'https://everia.club/0000/00/00/TITLE'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'EveriaTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '(/tag/[^/?#]+)'
		example:     'https://everia.club/tag/TAG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'EveriaCategoryExtractor'
		subcategory: 'category'
		pattern:     base_pattern + '(/category/[^/?#]+)'
		example:     'https://everia.club/category/CATEGORY'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'EveriaDateExtractor'
		subcategory: 'date'
		pattern:     base_pattern + r'(/\d{4}(?:/\d{2})?(?:/\d{2})?)(?:/page/\d+)?/?$'
		example:     'https://everia.club/0000/00/00'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'EveriaSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/(?:page/\d+/)?\?s=([^&#]+)'
		example:     'https://everia.club/?s=SEARCH'
		new:         extractor.unported
	},
]
