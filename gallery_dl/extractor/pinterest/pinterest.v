// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.pinterest.com/
module pinterest

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:\w+\.)?pinterest\.[\w.]+'

// site is what the classes have in common.
const site = Class{
	category:     'pinterest'
	filename_fmt: '{category}_{id}{media_id|page_id:?_//}.{extension}'
	archive_fmt:  '{id}{media_id|page_id}'
	root:         'https://www.pinterest.com'
}

pub const classes = [
	Class{
		...site
		name:        'PinterestUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?!pin/)([^/?#]+)(?:/_saved)?/?\$'
		example:     'https://www.pinterest.com/USER/'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'PinterestAllpinsExtractor'
		subcategory:   'allpins'
		directory_fmt: ['{category}', '{user}']
		pattern:       base_pattern + '/(?!pin/)([^/?#]+)/pins/?\$'
		example:       'https://www.pinterest.com/USER/pins/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PinterestCreatedExtractor'
		subcategory:   'created'
		directory_fmt: ['{category}', '{user}']
		pattern:       base_pattern + '/(?!pin/)([^/?#]+)/_created/?\$'
		example:       'https://www.pinterest.com/USER/_created/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PinterestSectionExtractor'
		subcategory:   'section'
		directory_fmt: ['{category}', '{board[owner][username]}', '{board[name]}', '{section[title]}']
		archive_fmt:   '{board[id]}_{id}'
		pattern:       base_pattern + '/(?!pin/)([^/?#]+)/([^/?#]+)/([^/?#]+)'
		example:       'https://www.pinterest.com/USER/BOARD/SECTION'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PinterestSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search}']
		pattern:       base_pattern + r'/search/pins/?\?q=([^&#]+)'
		example:       'https://www.pinterest.com/search/pins/?q=QUERY'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'PinterestPinExtractor'
		subcategory: 'pin'
		pattern:     base_pattern + '/pin/([^/?#]+)(?!.*#related\$)'
		example:     'https://www.pinterest.com/pin/12345/'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'PinterestBoardExtractor'
		subcategory:   'board'
		directory_fmt: ['{category}', '{board[owner][username]}', '{board[name]}']
		archive_fmt:   '{board[id]}_{id}'
		pattern:       base_pattern + '/(?!pin/)([^/?#]+)/([^/?#]+)/?(?!.*#related\$)'
		example:       'https://www.pinterest.com/USER/BOARD/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PinterestRelatedPinExtractor'
		subcategory:   'related-pin'
		directory_fmt: ['{category}', 'related {original_pin[id]}']
		pattern:       base_pattern + '/pin/([^/?#]+).*#related\$'
		example:       'https://www.pinterest.com/pin/12345/#related'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PinterestRelatedBoardExtractor'
		subcategory:   'related-board'
		directory_fmt: ['{category}', '{board[owner][username]}', '{board[name]}', 'related']
		archive_fmt:   '{board[id]}_{id}'
		pattern:       base_pattern + '/(?!pin/)([^/?#]+)/([^/?#]+)/?#related\$'
		example:       'https://www.pinterest.com/USER/BOARD/#related'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'PinterestPinitExtractor'
		subcategory: 'pinit'
		pattern:     r'(?:https?://)?pin\.it/([^/?#]+)'
		example:     'https://pin.it/abcde'
		new:         extractor.unported
	},
]
