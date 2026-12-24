// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.iwara.tv/
module iwara

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?iwara\.(tv|ai)'

// site is what the classes have in common.
const site = Class{
	category:      'iwara'
	directory_fmt: ['{category}', '{user[name]}']
	filename_fmt:  '{date} {id} {title[:200]} {filename}.{extension}'
	archive_fmt:   '{type} {user[name]} {id} {file_id}'
	root:          'https://www.iwara.tv'
}

pub const classes = [
	Class{
		...site
		name:        'IwaraUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + '/profile/([^/?#]+)/?\$'
		example:     'https://www.iwara.tv/profile/USERNAME'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'IwaraUserImagesExtractor'
		subcategory: 'user-images'
		pattern:     base_pattern + r'/profile/([^/?#]+)/images(?:\?([^#]+))?'
		example:     'https://www.iwara.tv/profile/USERNAME/images'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'IwaraUserVideosExtractor'
		subcategory: 'user-videos'
		pattern:     base_pattern + r'/profile/([^/?#]+)/videos(?:\?([^#]+))?'
		example:     'https://www.iwara.tv/profile/USERNAME/videos'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'IwaraUserPlaylistsExtractor'
		subcategory: 'user-playlists'
		pattern:     base_pattern + r'/profile/([^/?#]+)/playlists(?:\?([^#]+))?'
		example:     'https://www.iwara.tv/profile/USERNAME/playlists'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'IwaraFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/profile/([^/?#]+)/following'
		example:     'https://www.iwara.tv/profile/USERNAME/following'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'IwaraFollowersExtractor'
		subcategory: 'followers'
		pattern:     base_pattern + '/profile/([^/?#]+)/followers'
		example:     'https://www.iwara.tv/profile/USERNAME/followers'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'IwaraImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + '/image/([^/?#]+)'
		example:     'https://www.iwara.tv/image/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'IwaraVideoExtractor'
		subcategory: 'video'
		pattern:     base_pattern + '/video/([^/?#]+)'
		example:     'https://www.iwara.tv/video/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'IwaraPlaylistExtractor'
		subcategory: 'playlist'
		pattern:     base_pattern + '/playlist/([^/?#]+)'
		example:     'https://www.iwara.tv/playlist/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'IwaraFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     base_pattern + '/favorites(?:/(image|video)s)?'
		example:     'https://www.iwara.tv/favorites/videos'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'IwaraSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search\?([^#]+)'
		example:     'https://www.iwara.tv/search?query=QUERY&type=TYPE'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'IwaraTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'/(image|video)s(?:\?([^#]+))?'
		example:     'https://www.iwara.tv/videos?tags=TAGS'
		new:         extractor.unported
	},
]
