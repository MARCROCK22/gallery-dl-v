// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://gelbooru.com/
module gelbooru

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?gelbooru\.com/(?:index\.php)?\?'

// site is what the classes have in common.
const site = Class{
	category:     'gelbooru'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	root:         'https://gelbooru.com'
}

pub const classes = [
	Class{
		...site
		name:          'GelbooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + 'page=post&s=list&tags=([^&#]*)'
		example:       'https://gelbooru.com/index.php?page=post&s=list&tags=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'GelbooruPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       base_pattern + r'page=pool&s=show&id=(\d+)'
		example:       'https://gelbooru.com/index.php?page=pool&s=show&id=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'GelbooruFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'favorites', '{favorite_id}']
		archive_fmt:   'f_{favorite_id}_{id}'
		pattern:       base_pattern + r'page=favorites&s=view&id=(\d+)'
		example:       'https://gelbooru.com/index.php?page=favorites&s=view&id=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'GelbooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'(?=(?:[^#]+&)?page=post(?:&|#|$))(?=(?:[^#]+&)?s=view(?:&|#|$))(?:[^#]+&)?id=(\d+)'
		example:     'https://gelbooru.com/index.php?page=post&s=view&id=12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:         'GelbooruRedirectExtractor'
		subcategory:  'redirect'
		filename_fmt: '{filename}.{extension}'
		pattern:      r'(?:https?://)?(?:www\.)?gelbooru\.com/redirect\.php\?s=([^&#]+)'
		example:      'https://gelbooru.com/redirect.php?s=BASE64'
		new:          extractor.unported
	},
]
