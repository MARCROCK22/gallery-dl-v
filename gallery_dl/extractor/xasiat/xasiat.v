// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.xasiat.com
module xasiat

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?xasiat\.com((?:/fr|/ja)?/albums'

// site is what the classes have in common.
const site = Class{
	category:      'xasiat'
	directory_fmt: ['{category}', '{title}']
	archive_fmt:   '{album_url}_{num}'
	root:          'https://www.xasiat.com'
}

pub const classes = [
	Class{
		...site
		name:        'XasiatAlbumExtractor'
		subcategory: 'album'
		pattern:     base_pattern + r'/(\d+)/[^/?#]+)'
		example:     'https://www.xasiat.com/albums/12345/TITLE/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'XasiatTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '/tags/[^/?#]+)'
		example:     'https://www.xasiat.com/albums/tags/TAG/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'XasiatCategoryExtractor'
		subcategory: 'category'
		pattern:     base_pattern + '/categories/[^/?#]+)'
		example:     'https://www.xasiat.com/albums/categories/CATEGORY/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'XasiatModelExtractor'
		subcategory: 'model'
		pattern:     base_pattern + '/models/[^/?#]+)'
		example:     'https://www.xasiat.com/albums/models/MODEL/'
		new:         extractor.unported
	},
]
