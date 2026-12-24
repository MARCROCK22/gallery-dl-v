// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Postmill instances
module postmill

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('postmill', [
	Instance{
		category: 'raddle'
		pattern:  r'(?:raddle\.me|c32zjeghcp5tj3kb72pltz56piei66drc63vkhn5yixiyk4cmerrjtid\.onion)'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:  'postmill'
	directory_fmt: ['{category}', '{instance}', '{forum}']
	filename_fmt:  '{id}_{title[:220]}.{extension}'
	archive_fmt:   '{filename}'
	family:        family
}

pub const classes = [
	Class{
		...site
		name:        'PostmillPostExtractor'
		subcategory: 'post'
		pattern:     r'/f/(\w+)/(\d+)'
		example:     'https://raddle.me/f/FORUM/123/TITLE'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PostmillShortURLExtractor'
		subcategory: 'shorturl'
		pattern:     r'(/\d+)$'
		example:     'https://raddle.me/123'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PostmillHomeExtractor'
		subcategory: 'home'
		pattern:     r'(/(?:featured|subscribed|all)?)(/(?:hot|new|active|top|controversial|most_commented))?(?:\?([^#]+))?$'
		example:     'https://raddle.me/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PostmillForumExtractor'
		subcategory: 'forum'
		pattern:     r'(/f/\w+)(/(?:hot|new|active|top|controversial|most_commented))?(?:\?([^#]+))?$'
		example:     'https://raddle.me/f/FORUM'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PostmillUserSubmissionsExtractor'
		subcategory: 'usersubmissions'
		pattern:     r'(/user/\w+/submissions)()(?:\?([^#]+))?$'
		example:     'https://raddle.me/user/USER/submissions'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PostmillTagExtractor'
		subcategory: 'tag'
		pattern:     r'(/tag/\w+)(/(?:hot|new|active|top|controversial|most_commented))?(?:\?([^#]+))?$'
		example:     'https://raddle.me/tag/TAG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PostmillSearchExtractor'
		subcategory: 'search'
		pattern:     r'(/search)()\?(q=[^#]+)$'
		example:     'https://raddle.me/search?q=QUERY'
		new:         extractor.unported
	},
]
