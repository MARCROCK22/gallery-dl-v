// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://pictoa.com/
module pictoa

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:[\w]+\.)?pictoa\.com(?:\.de)?'

// site is what the classes have in common.
const site = Class{
	category:      'pictoa'
	directory_fmt: ['{category}', '{album_id} {album_title}']
	filename_fmt:  '{id}.{extension}'
	archive_fmt:   '{id}'
	root:          'https://pictoa.com'
}

pub const classes = [
	Class{
		...site
		name:        'PictoaImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/albums/(?:[\w-]+-)?(\d+)/(\d+)'
		example:     'https://www.pictoa.com/albums/NAME-12345/12345.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PictoaAlbumExtractor'
		subcategory: 'album'
		pattern:     base_pattern + r'/albums/(?:[\w-]+-)?(\d+).html'
		example:     'https://www.pictoa.com/albums/NAME-12345.html'
		new:         extractor.unported
	},
]
