// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://anime-pictures.net/
module animepictures

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?anime\-pictures\.net'

// site is what the classes have in common.
const site = Class{
	category:          'animepictures'
	basecategory:      'booru'
	filename_fmt:      '{category}_{id}_{md5}.{extension}'
	root:              'https://anime-pictures.net'
	request_interval:  '1.0'
	download_interval: '5.0'
}

pub const classes = [
	Class{
		...site
		name:        'AnimepicturesPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/posts/(\d+)'
		example:     'https://anime-pictures.net/posts/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'AnimepicturesFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'Favorites', '{favorite_id}']
		archive_fmt:   'f_{favorite_id}_{id}'
		pattern:       base_pattern + r'/posts\?(favorite_by=[^#]+)'
		example:       'https://anime-pictures.net/posts?favorite_by=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'AnimepicturesTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/posts\?([^#]+)'
		example:       'https://anime-pictures.net/posts?search_tag=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'AnimepicturesStarsExtractor'
		subcategory:   'stars'
		directory_fmt: ['{category}', 'Stars']
		archive_fmt:   's_{id}'
		pattern:       base_pattern + r'/stars(?:\?([^#]+))?'
		example:       'https://anime-pictures.net/stars'
		new:           extractor.unported
	},
]
