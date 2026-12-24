// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://steamcommunity.com/
module steamcommunity

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?steamcommunity.com'

// site is what the classes have in common.
const site = Class{
	category:         'steamcommunity'
	directory_fmt:    ['{category}', '{game}', '{section!c}']
	filename_fmt:     '{file_id}{title:? //}{description:? //X180/…/}.{extension}'
	archive_fmt:      '{game_appid}_{file_id}_{ugc_id}'
	root:             'https://steamcommunity.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'SteamcommunitySharedfileExtractor'
		subcategory: 'sharedfile'
		pattern:     base_pattern + r'/sharedfiles/filedetails/\?id=(\d+)'
		example:     'https://steamcommunity.com/sharedfiles/filedetails/?id=12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SteamcommunityGameExtractor'
		subcategory: 'game'
		pattern:     base_pattern + r'/app/(\d+)/((?:screenshot|image)s)(?:/?\?([^#]+))?'
		example:     'https://steamcommunity.com/app/12345/screenshots/'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'SteamcommunityUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{creator} ({creator_sid})', '{section!c}']
		pattern:       base_pattern + r'/(id/[^/?#]+|profiles/\d+)/((?:screenshot|image)s)(?:/?\?([^#]+))?'
		example:       'https://steamcommunity.com/id/USER/screenshots/'
		new:           extractor.unported
	},
]
