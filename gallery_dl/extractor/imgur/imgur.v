// Copyright 2015-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imgur.com/
module imgur

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.|[im]\.)?imgur\.(?:com|io)'

// site is what the classes have in common.
const site = Class{
	category: 'imgur'
	root:     'https://imgur.com'
}

pub const classes = [
	Class{
		...site
		name:         'ImgurImageExtractor'
		subcategory:  'image'
		filename_fmt: '{category}_{id}{title:?_//}.{extension}'
		archive_fmt:  '{id}'
		pattern:      base_pattern + r'/(?!gallery|search)(?:r/\w+/)?(?:[^/?#]+-)?(\w{7}|\w{5})[sbtmlh]?'
		example:      'https://imgur.com/abcdefg'
		new:          extractor.unported
	},
	Class{
		...site
		name:          'ImgurAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album[id]}{album[title]:? - //}']
		filename_fmt:  '{category}_{album[id]}_{num:>03}_{id}.{extension}'
		archive_fmt:   '{album[id]}_{id}'
		pattern:       base_pattern + r'/a/(?:[^/?#]+-)?(\w{7}|\w{5})'
		example:       'https://imgur.com/a/abcde'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ImgurGalleryExtractor'
		subcategory: 'gallery'
		pattern:     base_pattern + r'/(?:gallery|t/\w+)/(?:[^/?#]+-)?(\w{7}|\w{5})'
		example:     'https://imgur.com/gallery/abcde'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgurUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/user/(?!me(?:/|$|\?|#))([^/?#]+)(?:/posts|/submitted)?/?$'
		example:     'https://imgur.com/user/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgurFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     base_pattern + '/user/([^/?#]+)/favorites/?\$'
		example:     'https://imgur.com/user/USER/favorites'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgurFavoriteFolderExtractor'
		subcategory: 'favorite-folder'
		pattern:     base_pattern + r'/user/([^/?#]+)/favorites/folder/(\d+)'
		example:     'https://imgur.com/user/USER/favorites/folder/12345/TITLE'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgurMeExtractor'
		subcategory: 'me'
		pattern:     base_pattern + '/user/me(?:/posts)?(/hidden)?'
		example:     'https://imgur.com/user/me'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgurSubredditExtractor'
		subcategory: 'subreddit'
		pattern:     base_pattern + '/r/([^/?#]+)/?\$'
		example:     'https://imgur.com/r/SUBREDDIT'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgurTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '/t/([^/?#]+)\$'
		example:     'https://imgur.com/t/TAG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImgurSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search(?:/[^?#]+)?/?\?q=([^&#]+)'
		example:     'https://imgur.com/search?q=UERY'
		new:         extractor.unported
	},
]
