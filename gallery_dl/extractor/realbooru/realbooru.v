// Copyright 2024-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://realbooru.com/
module realbooru

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?realbooru\.com'

// site is what the classes have in common.
const site = Class{
	category:     'realbooru'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	root:         'https://realbooru.com'
}

pub const classes = [
	Class{
		...site
		name:          'RealbooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/index\.php\?page=post&s=list&tags=([^&#]*)'
		example:       'https://realbooru.com/index.php?page=post&s=list&tags=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'RealbooruFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'favorites', '{favorite_id}']
		archive_fmt:   'f_{favorite_id}_{id}'
		pattern:       base_pattern + r'/index\.php\?page=favorites&s=view&id=(\d+)'
		example:       'https://realbooru.com/index.php?page=favorites&s=view&id=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'RealbooruPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool} {pool_name}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       base_pattern + r'/index\.php\?page=pool&s=show&id=(\d+)'
		example:       'https://realbooru.com/index.php?page=pool&s=show&id=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'RealbooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/index\.php\?page=post&s=view&id=(\d+)'
		example:     'https://realbooru.com/index.php?page=post&s=view&id=12345'
		new:         extractor.unported
	},
]
