// Copyright 2020-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://aryion.com/
module aryion

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?aryion\.com/g4'

// site is what the classes have in common.
const site = Class{
	category:       'aryion'
	filename_fmt:   '{id} {title}.{extension}'
	root:           'https://aryion.com'
	cookies_domain: '.aryion.com'
}

pub const classes = [
	Class{
		...site
		name:             'AryionGalleryExtractor'
		subcategory:      'gallery'
		categorytransfer: true
		directory_fmt:    ['{category}', '{user!l}', '{path:I}']
		archive_fmt:      '{id}'
		pattern:          base_pattern + r'/(?:gallery/|user/|latest.php\?name=)([^/?#]+)'
		example:          'https://aryion.com/g4/gallery/USER'
		new:              extractor.unported
	},
	Class{
		...site
		name:          'AryionFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{user!l}', 'favorites', '{folder}']
		archive_fmt:   'f_{user}_{id}'
		pattern:       base_pattern + '/favorites/([^/?#]+)(?:/([^?#]+))?'
		example:       'https://aryion.com/g4/favorites/USER'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'AryionWatchExtractor'
		subcategory:   'watch'
		directory_fmt: ['{category}', '{user!l}']
		archive_fmt:   '{id}'
		pattern:       base_pattern + r'/messagepage\.php()'
		example:       'https://aryion.com/g4/messagepage.php'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'AryionTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', 'tags', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/tags\.php\?([^#]+)'
		example:       'https://aryion.com/g4/tags.php?tag=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'AryionSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'searches',
			'{search[prefix]}{search[q]|search[tags]|search[user]}']
		archive_fmt:   's_{search[prefix]}{search[q]|search[tags]|search[user]}_{id}'
		pattern:       base_pattern + r'/search\.php\?([^#]+)'
		example:       'https://aryion.com/g4/search.php?q=TEXT&tags=TAGS&user=USER'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'AryionPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{user!l}', '{path:I}']
		archive_fmt:   '{id}'
		pattern:       base_pattern + r'/view/(\d+)'
		example:       'https://aryion.com/g4/view/12345'
		new:           extractor.unported
	},
]
