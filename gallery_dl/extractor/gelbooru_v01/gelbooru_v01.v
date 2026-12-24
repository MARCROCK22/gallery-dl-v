// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Gelbooru Beta 0.1.11 sites
module gelbooru_v01

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('gelbooru_v01', [
	Instance{
		category: 'thecollection'
		root:     'https://the-collection.booru.org'
		pattern:  r'the-collection\.booru\.org'
	},
	Instance{
		category: 'illusioncardsbooru'
		root:     'https://illusioncards.booru.org'
		pattern:  r'illusioncards\.booru\.org'
	},
	Instance{
		category: 'allgirlbooru'
		root:     'https://allgirl.booru.org'
		pattern:  r'allgirl\.booru\.org'
	},
	Instance{
		category: 'drawfriends'
		root:     'https://drawfriends.booru.org'
		pattern:  r'drawfriends\.booru\.org'
	},
	Instance{
		category: 'vidyart2'
		root:     'https://vidyart2.booru.org'
		pattern:  r'vidyart2\.booru\.org'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'gelbooru_v01'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'GelbooruV01TagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'/index\.php\?page=post&s=list&tags=([^&#]+)'
		example:       'https://allgirl.booru.org/index.php?page=post&s=list&tags=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'GelbooruV01FavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'favorites', '{favorite_id}']
		archive_fmt:   'f_{favorite_id}_{id}'
		pattern:       r'/index\.php\?page=favorites&s=view&id=(\d+)'
		example:       'https://allgirl.booru.org/index.php?page=favorites&s=view&id=1'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'GelbooruV01PostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     r'/index\.php\?page=post&s=view&id=(\d+)'
		example:     'https://allgirl.booru.org/index.php?page=post&s=view&id=12345'
		new:         extractor.unported
	},
]
