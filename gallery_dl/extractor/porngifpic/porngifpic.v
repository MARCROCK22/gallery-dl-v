// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.porngifpic.com/
module porngifpic

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?porngifpic\.com'

// site is what the classes have in common.
const site = Class{
	category:     'porngifpic'
	filename_fmt: '{id}_{filename}.{extension}'
	archive_fmt:  '{id}'
	root:         'https://www.porngifpic.com'
}

pub const classes = [
	Class{
		...site
		name:        'PorngifpicPinExtractor'
		subcategory: 'pin'
		pattern:     base_pattern + '/pin/(?:[^/?#]+-)?([0-9a-f]{24})'
		example:     'https://www.porngifpic.com/pin/TITLE-0123456789abcdef01234567'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'PorngifpicCategoryExtractor'
		subcategory:   'category'
		directory_fmt: ['{category}', '{tag}']
		pattern:       base_pattern + '/category/([^/?#]+)'
		example:       'https://www.porngifpic.com/category/CATEGORY'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PorngifpicSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'search', '{search}']
		pattern:       base_pattern + '/search/([^/?#]+)'
		example:       'https://www.porngifpic.com/search/blonde'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PorngifpicUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user}']
		pattern:       base_pattern + '/user-profile/([^/?#]+)'
		example:       'https://www.porngifpic.com/user-profile/USER'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PorngifpicBoardExtractor'
		subcategory:   'board'
		directory_fmt: ['{category}', '{board}']
		pattern:       base_pattern + '/board/(?:[^/?#]+-)?([0-9a-f]{24})'
		example:       'https://www.porngifpic.com/board/TITLE-0123456789abcdef01234567'
		new:           extractor.unported
	},
]
