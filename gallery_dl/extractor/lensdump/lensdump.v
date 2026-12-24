// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://lensdump.com/
module lensdump

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?lensdump\.com'

// site is what the classes have in common.
const site = Class{
	category: 'lensdump'
	root:     'https://lensdump.com'
}

pub const classes = [
	Class{
		...extractor.gallery_class
		name:        'LensdumpAlbumExtractor'
		category:    'lensdump'
		subcategory: 'album'
		root:        'https://lensdump.com'
		pattern:     base_pattern + r'/a/(\w+)(?:/?\?([^#]+))?'
		example:     'https://lensdump.com/a/ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'LensdumpAlbumsExtractor'
		subcategory: 'albums'
		pattern:     base_pattern + r'/(?![ai]/)([^/?#]+)(?:/?\?([^#]+))?'
		example:     'https://lensdump.com/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:         'LensdumpImageExtractor'
		subcategory:  'image'
		filename_fmt: '{category}_{id}{title:?_//}.{extension}'
		archive_fmt:  '{id}'
		pattern:      r'(?:https?://)?(?:(?:i\d?\.)?lensdump\.com|\w\.l3n\.co)/(?:i/)?(\w+)'
		example:      'https://lensdump.com/i/ID'
		new:          extractor.unported
	},
]
