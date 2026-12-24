// Copyright 2020-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://inkbunny.net/
module inkbunny

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?inkbunny\.net'

// site is what the classes have in common.
const site = Class{
	category:      'inkbunny'
	directory_fmt: ['{category}', '{username!l}']
	filename_fmt:  '{submission_id} {file_id} {title}.{extension}'
	archive_fmt:   '{file_id}'
	root:          'https://inkbunny.net'
}

pub const classes = [
	Class{
		...site
		name:        'InkbunnyUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?!s/)(gallery/|scraps/)?(\w+)(?:$|[/?#])'
		example:     'https://inkbunny.net/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InkbunnyPoolExtractor'
		subcategory: 'pool'
		pattern:     base_pattern + r'/(?:poolview_process\.php\?pool_id=(\d+)|submissionsviewall\.php\?((?:[^#]+&)?mode=pool(?:&[^#]+)?))'
		example:     'https://inkbunny.net/poolview_process.php?pool_id=12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'InkbunnyFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{favs_username!l}', 'Favorites']
		pattern:       base_pattern + r'/(?:userfavorites_process\.php\?favs_user_id=(\d+)|submissionsviewall\.php\?((?:[^#]+&)?mode=userfavs(?:&[^#]+)?))'
		example:       'https://inkbunny.net/userfavorites_process.php?favs_user_id=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'InkbunnyUnreadExtractor'
		subcategory: 'unread'
		pattern:     base_pattern + r'/submissionsviewall\.php\?((?:[^#]+&)?mode=unreadsubs(?:&[^#]+)?)'
		example:     'https://inkbunny.net/submissionsviewall.php?text=&mode=unreadsubs&type='
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InkbunnySearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/submissionsviewall\.php\?((?:[^#]+&)?mode=search(?:&[^#]+)?)'
		example:     'https://inkbunny.net/submissionsviewall.php?text=TAG&mode=search&type='
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InkbunnyFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + r'/(?:watchlist_process\.php\?mode=watching&user_id=(\d+)|usersviewall\.php\?((?:[^#]+&)?mode=watching(?:&[^#]+)?))'
		example:     'https://inkbunny.net/watchlist_process.php?mode=watching&user_id=12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InkbunnyPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/s/(\d+)'
		example:     'https://inkbunny.net/s/12345'
		new:         extractor.unported
	},
]
