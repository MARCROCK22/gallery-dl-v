// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.imagefap.com/
module imagefap

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.|beta\.)?imagefap\.com'

// site is what the classes have in common.
const site = Class{
	category:         'imagefap'
	directory_fmt:    ['{category}', '{gallery_id} {title}']
	filename_fmt:     '{category}_{gallery_id}_{num:?/_/>04}{filename}.{extension}'
	archive_fmt:      '{gallery_id}_{image_id}'
	root:             'https://www.imagefap.com'
	request_interval: '2.0-4.0'
}

pub const classes = [
	Class{
		...site
		name:        'ImagefapGalleryExtractor'
		subcategory: 'gallery'
		pattern:     base_pattern + r'/(?:gallery\.php\?gid=|gallery/|pictures/)(\d+)'
		example:     'https://www.imagefap.com/gallery/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImagefapImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/photo/(\d+)'
		example:     'https://www.imagefap.com/photo/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImagefapFolderExtractor'
		subcategory: 'folder'
		pattern:     base_pattern + r'/(?:organizer/|(?:usergallery\.php\?user(id)?=([^&#]+)&|profile/([^/?#]+)/galleries\?)folderid=(?!0\b))(\d+|-1)'
		example:     'https://www.imagefap.com/organizer/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ImagefapUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?:profile(?:\.php\?user=|/)([^/?#]+)(?:/galleries(?:\?folderid=0)?)?|usergallery\.php\?userid=(\d+))(?:$|#)'
		example:     'https://www.imagefap.com/profile/USER'
		new:         extractor.unported
	},
]
