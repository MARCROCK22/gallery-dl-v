// Copyright 2023-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Chevereto galleries
module chevereto

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('chevereto', [
	Instance{
		category: 'jpgfish'
		root:     'https://jpg7.cr'
		pattern:  r'(?:www\.)?jpe?g\d?\.(?:cr|su|pet|fish(?:ing)?|church)'
	},
	Instance{
		category: 'imglike'
		root:     'https://imglike.com'
		pattern:  r'(?:www\.)?imglike\.com'
	},
	Instance{
		category: 'putmega'
		root:     'https://putmega.com'
		pattern:  r'(?:www\.)?putme(?:ga\.com|\.ga)'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:  'chevereto'
	parent:        true
	directory_fmt: ['{category}', '{user}', '{album}']
	archive_fmt:   '{id}'
	family:        family
}

pub const classes = [
	Class{
		...site
		name:        'CheveretoFileExtractor'
		subcategory: 'file'
		pattern:     '(/(?:im(?:g|age)|video|i)/[^/?#]+)'
		example:     'https://jpg7.cr/img/TITLE.ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CheveretoAlbumExtractor'
		subcategory: 'album'
		pattern:     '(/a(?:lbum)?/[^/?#]+(?:/sub)?)'
		example:     'https://jpg7.cr/album/TITLE.ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CheveretoCategoryExtractor'
		subcategory: 'category'
		pattern:     '(/category/[^/?#]+)'
		example:     'https://imglike.com/category/TITLE'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'CheveretoUserExtractor'
		subcategory: 'user'
		pattern:     '(/[^/?#]+(?:/albums)?)'
		example:     'https://jpg7.cr/USER'
		new:         extractor.unported
	},
]
