// Copyright 2020-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://redgifs.com/
module redgifs

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:     'redgifs'
	filename_fmt: '{category}_{gallery:?//[:11]}{num:?_/_/>02}{id}.{extension}'
	archive_fmt:  '{id}'
	root:         'https://www.redgifs.com'
}

pub const classes = [
	Class{
		...site
		name:          'RedgifsUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{userName}']
		pattern:       r'(?:https?://)?(?:\w+\.)?redgifs\.com/users/([^/?#]+)/?(?:\?([^#]+))?$'
		example:       'https://www.redgifs.com/users/USER'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'RedgifsCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{collection[userName]}', '{collection[folderName]}']
		archive_fmt:   '{collection[folderId]}_{id}'
		pattern:       r'(?:https?://)?(?:www\.)?redgifs\.com/users/([^/?#]+)/collections/([^/?#]+)'
		example:       'https://www.redgifs.com/users/USER/collections/ID'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'RedgifsCollectionsExtractor'
		subcategory: 'collections'
		pattern:     r'(?:https?://)?(?:www\.)?redgifs\.com/users/([^/?#]+)/collections/?$'
		example:     'https://www.redgifs.com/users/USER/collections'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'RedgifsNichesExtractor'
		subcategory: 'niches'
		pattern:     r'(?:https?://)?(?:www\.)?redgifs\.com/niches/([^/?#]+)/?(?:\?([^#]+))?$'
		example:     'https://www.redgifs.com/niches/NAME'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'RedgifsSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search}']
		pattern:       r'(?:https?://)?(?:\w+\.)?redgifs\.com/(?:gifs/([^/?#]+)|search(?:/gifs)?()|browse)(?:/?\?([^#]+))?'
		example:       'https://www.redgifs.com/gifs/TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'RedgifsImageExtractor'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:(?:\w+\.)?redgifs\.com/(?:watch|ifr)|(?:\w+\.)?gfycat\.com(?:/gifs/detail|/\w+)?|(?:www\.)?gifdeliverynetwork\.com|i\.redgifs\.com/i)/([A-Za-z0-9]+)'
		example:     'https://redgifs.com/watch/ID'
		new:         extractor.unported
	},
]
