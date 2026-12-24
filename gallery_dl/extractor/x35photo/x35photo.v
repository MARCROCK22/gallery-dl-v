// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://35photo.pro/
module x35photo

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:     '35photo'
	filename_fmt: '{id}{title:?_//}_{num:>02}.{extension}'
	root:         'https://35photo.pro'
}

pub const classes = [
	Class{
		...site
		name:          '_35photoUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user}']
		archive_fmt:   '{id}_{num}'
		pattern:       r'(?:https?://)?(?:[a-z]+\.)?35photo\.pro/(?!photo_|genre_|tags/|rating/)([^/?#]+)'
		example:       'https://35photo.pro/USER'
		new:           extractor.unported
	},
	Class{
		...site
		name:          '_35photoTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', 'Tags', '{search_tag}']
		archive_fmt:   't{search_tag}_{id}_{num}'
		pattern:       r'(?:https?://)?(?:[a-z]+\.)?35photo\.pro/tags/([^/?#]+)'
		example:       'https://35photo.pro/tags/TAG/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          '_35photoGenreExtractor'
		subcategory:   'genre'
		directory_fmt: ['{category}', 'Genre', '{genre}']
		archive_fmt:   'g{genre_id}_{id}_{num}'
		pattern:       r'(?:https?://)?(?:[a-z]+\.)?35photo\.pro/genre_(\d+)(/new/)?'
		example:       'https://35photo.pro/genre_12345/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          '_35photoImageExtractor'
		subcategory:   'image'
		directory_fmt: ['{category}', '{user}']
		archive_fmt:   '{id}_{num}'
		pattern:       r'(?:https?://)?(?:[a-z]+\.)?35photo\.pro/photo_(\d+)'
		example:       'https://35photo.pro/photo_12345/'
		new:           extractor.unported
	},
]
