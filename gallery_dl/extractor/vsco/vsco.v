// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://vsco.co/
module vsco

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?vsco\.co'

// site is what the classes have in common.
const site = Class{
	category:      'vsco'
	directory_fmt: ['{category}', '{user}']
	filename_fmt:  '{id}.{extension}'
	archive_fmt:   '{id}'
	root:          'https://vsco.co'
	browser:       'firefox'
}

pub const classes = [
	Class{
		...site
		name:        'VscoUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + '/([^/?#]+)/?\$'
		example:     'https://vsco.co/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'VscoGalleryExtractor'
		subcategory: 'gallery'
		pattern:     base_pattern + '/([^/?#]+)/(?:gallery|images)'
		example:     'https://vsco.co/USER/gallery'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'VscoCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{user}', 'collection']
		archive_fmt:   'c_{user}_{id}'
		pattern:       base_pattern + '/([^/?#]+)/collection'
		example:       'https://vsco.co/USER/collection/1'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'VscoSpaceExtractor'
		subcategory:   'space'
		directory_fmt: ['{category}', 'space', '{user}']
		archive_fmt:   's_{user}_{id}'
		pattern:       base_pattern + '/spaces/([^/?#]+)'
		example:       'https://vsco.co/spaces/a1b2c3d4e5f'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'VscoSpacesExtractor'
		subcategory: 'spaces'
		pattern:     base_pattern + '/([^/?#]+)/spaces'
		example:     'https://vsco.co/USER/spaces'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'VscoAvatarExtractor'
		subcategory: 'avatar'
		pattern:     base_pattern + '/([^/?#]+)/avatar'
		example:     'https://vsco.co/USER/avatar'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'VscoImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + '/([^/?#]+)/media/([0-9a-fA-F]+)'
		example:     'https://vsco.co/USER/media/0123456789abcdef'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'VscoVideoExtractor'
		subcategory: 'video'
		pattern:     base_pattern + '/([^/?#]+)/video/([^/?#]+)'
		example:     'https://vsco.co/USER/video/012345678-9abc-def0'
		new:         extractor.unported
	},
]
