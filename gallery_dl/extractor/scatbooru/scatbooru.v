// Copyright 2026 Mike Fährmann & Instface
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://scatbooru.co.uk/
module scatbooru

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?scatbooru\.co\.uk'

// site is what the classes have in common.
const site = Class{
	category:     'scatbooru'
	basecategory: 'gelbooru_v01'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	root:         'https://scatbooru.co.uk'
}

pub const classes = [
	Class{
		...site
		name:          'ScatbooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/\?page=post&s=list&tags=([^&#]+)'
		example:       'https://scatbooru.co.uk/?page=post&s=list&tags=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ScatbooruFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'favorites', '{favorite_id}']
		archive_fmt:   'f_{favorite_id}_{id}'
		pattern:       base_pattern + r'/\?page=favorites&s=view&id=(\d+)'
		example:       'https://scatbooru.co.uk/?page=favorites&s=view&id=1'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ScatbooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/\?page=post&s=view&id=(\d+)'
		example:     'https://scatbooru.co.uk/?page=post&s=view&id=12345'
		new:         extractor.unported
	},
]
