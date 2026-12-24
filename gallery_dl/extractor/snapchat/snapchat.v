// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.snapchat.com/
module snapchat

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?snapchat\.com'

// site is what the classes have in common.
const site = Class{
	category:       'snapchat'
	directory_fmt:  ['{category}', '{user}']
	filename_fmt:   '{date} {id}{num:?_//>02} {title[b:150]}{file_id:? [/]/}.{extension}'
	archive_fmt:    '{date}_{id}_{num}_{file_id}'
	root:           'https://www.snapchat.com'
	cookies_domain: '.snapchat.com'
}

pub const classes = [
	Class{
		...site
		name:        'SnapchatAvatarExtractor'
		subcategory: 'avatar'
		pattern:     base_pattern + r'/(?:@|add/)([^/\?#]+)/avatar'
		example:     'https://www.snapchat.com/@username/avatar'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SnapchatStoryExtractor'
		subcategory: 'story'
		pattern:     base_pattern + r'/(?:@|add/)([^/\?#]+)/(?:highlight/)?[^/\?#]{20,}'
		example:     'https://www.snapchat.com/@username/highlight/c3050cba-2f43-4e06-8ac4-d79069bac22f'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SnapchatSpotlightExtractor'
		subcategory: 'spotlight'
		pattern:     base_pattern + r'/(?:(?:@|add/)([^/\?#]+)/)?spotlight/[^/\?#]+'
		example:     'https://www.snapchat.com/spotlight/W7_EDlXWTBiXAEEniNoMPwAAYdGFzb3FpYXVuAZqDMm6sAZqDMm6VAAAAAQ'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SnapchatStoriesExtractor'
		subcategory: 'stories'
		pattern:     base_pattern + r'/(?:@|add/)([^/\?#]+)/(?:stories|highlights)'
		example:     'https://www.snapchat.com/@username/stories'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SnapchatSpotlightsExtractor'
		subcategory: 'spotlights'
		pattern:     base_pattern + r'/(?:@|add/)([^/\?#]+)/spotlights'
		example:     'https://www.snapchat.com/@username/spotlights'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SnapchatUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?:@|add/)([^/\?#]+)$'
		example:     'https://www.snapchat.com/@username'
		new:         extractor.unported
	},
]
