// Copyright 2015-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for nijie instances
module nijie

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('Nijie', [
	Instance{
		category: 'nijie'
		root:     'https://nijie.info'
		pattern:  r'(?:www\.)?nijie\.info'
	},
	Instance{
		category: 'horne'
		root:     'https://horne.red'
		pattern:  r'(?:www\.)?horne\.red'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:     'Nijie'
	directory_fmt:    ['{category}', '{user_id}']
	filename_fmt:     '{image_id}_p{num}.{extension}'
	archive_fmt:      '{image_id}_{num}'
	request_interval: '2.0-4.0'
	family:           family
}

pub const classes = [
	Class{
		...site
		name:        'NijieUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     r'/members\.php\?id=(\d+)'
		example:     'https://nijie.info/members.php?id=12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NijieIllustrationExtractor'
		subcategory: 'illustration'
		pattern:     r'/members_illust\.php\?id=(\d+)'
		example:     'https://nijie.info/members_illust.php?id=12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NijieDoujinExtractor'
		subcategory: 'doujin'
		pattern:     r'/members_dojin\.php\?id=(\d+)'
		example:     'https://nijie.info/members_dojin.php?id=12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'NijieFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'bookmarks', '{user_id}']
		archive_fmt:   'f_{user_id}_{image_id}_{num}'
		pattern:       r'/user_like_illust_view\.php\?id=(\d+)'
		example:       'https://nijie.info/user_like_illust_view.php?id=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'NijieNuitaExtractor'
		subcategory:   'nuita'
		directory_fmt: ['{category}', 'nuita', '{user_id}']
		archive_fmt:   'n_{user_id}_{image_id}_{num}'
		pattern:       r'/history_nuita\.php\?id=(\d+)'
		example:       'https://nijie.info/history_nuita.php?id=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'NijieFeedExtractor'
		subcategory: 'feed'
		pattern:     r'/like_user_view\.php'
		example:     'https://nijie.info/like_user_view.php'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NijieFollowedExtractor'
		subcategory: 'followed'
		pattern:     r'/like_my\.php'
		example:     'https://nijie.info/like_my.php'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'NijieImageExtractor'
		subcategory: 'image'
		pattern:     r'/view(?:_popup)?\.php\?id=(\d+)'
		example:     'https://nijie.info/view.php?id=12345'
		new:         extractor.unported
	},
]
