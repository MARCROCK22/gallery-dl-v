// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.sex.com/
module sexcom

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?sex\.com(?:/[a-z]{2})?'

// site is what the classes have in common.
const site = Class{
	category:     'sexcom'
	filename_fmt: '{pin_id}{title:? //}.{extension}'
	archive_fmt:  '{pin_id}'
	root:         'https://www.sex.com'
}

pub const classes = [
	Class{
		...site
		name:        'SexcomPinExtractor'
		subcategory: 'pin'
		pattern:     base_pattern + r'(/(?:\w\w/(?:pic|gif|video)s|pin)/\d+/?)(?!.*#related$)'
		example:     'https://www.sex.com/pin/12345-TITLE/'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'SexcomRelatedPinExtractor'
		subcategory:   'related-pin'
		directory_fmt: ['{category}', 'related {original_pin[pin_id]}']
		pattern:       base_pattern + r'(/pin/(\d+)/?).*#related$'
		example:       'https://www.sex.com/pin/12345#related'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'SexcomPinsExtractor'
		subcategory:   'pins'
		directory_fmt: ['{category}', '{user}']
		pattern:       base_pattern + '/user/([^/?#]+)/pins/'
		example:       'https://www.sex.com/user/USER/pins/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'SexcomLikesExtractor'
		subcategory:   'likes'
		directory_fmt: ['{category}', '{user}', 'Likes']
		pattern:       base_pattern + '/user/([^/?#]+)/likes/'
		example:       'https://www.sex.com/user/USER/likes/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'SexcomBoardExtractor'
		subcategory:   'board'
		directory_fmt: ['{category}', '{user}', '{board}']
		pattern:       base_pattern + '/user/([^/?#]+)/(?!(?:following|pins|repins|likes)/)([^/?#]+)'
		example:       'https://www.sex.com/user/USER/BOARD/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'SexcomFeedExtractor'
		subcategory:   'feed'
		directory_fmt: ['{category}', 'feed']
		pattern:       base_pattern + '/feed'
		example:       'https://www.sex.com/feed/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'SexcomSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'search', '{search[search]}']
		pattern:       base_pattern + r'/(?:(pic|gif|video)s(?:\?(search=[^#]+)$|/([^/?#]*))|search/(pic|gif|video)s)/?(?:\?([^#]+))?'
		example:       'https://www.sex.com/search/pics?query=QUERY'
		new:           extractor.unported
	},
]
