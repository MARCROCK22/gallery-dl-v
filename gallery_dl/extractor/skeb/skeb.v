// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://skeb.jp/
module skeb

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?skeb\.jp'

// site is what the classes have in common.
const site = Class{
	category:      'skeb'
	directory_fmt: ['{category}', '{creator[screen_name]}']
	filename_fmt:  '{post_num}_{file_id}.{extension}'
	archive_fmt:   '{post_num}_{_file_id}_{content_category}'
	root:          'https://skeb.jp'
}

pub const classes = [
	Class{
		...site
		name:        'SkebPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/@([^/?#]+)/works/(\d+)'
		example:     'https://skeb.jp/@USER/works/123'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SkebWorksExtractor'
		subcategory: 'works'
		pattern:     base_pattern + '/@([^/?#]+)/works'
		example:     'https://skeb.jp/@USER/works'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SkebSentrequestsExtractor'
		subcategory: 'sentrequests'
		pattern:     base_pattern + '/@([^/?#]+)/sent[ _-]?requests'
		example:     'https://skeb.jp/@USER/sentrequests'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SkebUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + '/@([^/?#]+)/?\$'
		example:     'https://skeb.jp/@USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SkebSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search\?q=([^&#]+)'
		example:     'https://skeb.jp/search?q=QUERY'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SkebFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/@([^/?#]+)/following_creators'
		example:     'https://skeb.jp/@USER/following_creators'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SkebFollowingUsersExtractor'
		subcategory: 'following-users'
		pattern:     base_pattern + '/following_users'
		example:     'https://skeb.jp/following_users'
		new:         extractor.unported
	},
]
