// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://sizebooru.com/
module sizebooru

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?sizebooru\.com'

// site is what the classes have in common.
const site = Class{
	category:         'sizebooru'
	basecategory:     'booru'
	filename_fmt:     '{id}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://sizebooru.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'SizebooruPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/Details/(\d+)'
		example:     'https://sizebooru.com/Details/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'SizebooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + '/Search/([^/?#]+)'
		example:       'https://sizebooru.com/Search/TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'SizebooruGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{gallery_name} ({gallery_id})']
		pattern:       base_pattern + r'/Galleries/List/(\d+)'
		example:       'https://sizebooru.com/Galleries/List/123'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'SizebooruUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', 'Uploads {user}']
		pattern:       base_pattern + '/Profile/Uploads/([^/?#]+)'
		example:       'https://sizebooru.com/Profile/Uploads/USER'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'SizebooruFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'Favorites {user}']
		pattern:       base_pattern + '/Profile/Favorites/([^/?#]+)'
		example:       'https://sizebooru.com/Profile/Favorites/USER'
		new:           extractor.unported
	},
]
