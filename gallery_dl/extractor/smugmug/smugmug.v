// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.smugmug.com/
module smugmug

import gallery_dl.extractor { Class }

const base_pattern = r'(?:smugmug:(?!album:)(?:https?://)?([^/]+)|(?:https?://)?([\w-]+)\.smugmug\.com)'

// site is what the classes have in common.
const site = Class{
	category:     'smugmug'
	filename_fmt: '{category}_{User[NickName]:?/_/}{Image[UploadKey]}_{Image[ImageKey]}.{extension}'
}

pub const classes = [
	Class{
		...site
		name:          'SmugmugAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{User[NickName]}', '{Album[Name]}']
		archive_fmt:   'a_{Album[AlbumKey]}_{Image[ImageKey]}'
		pattern:       'smugmug:album:([^:]+)\$'
		example:       'smugmug:album:ID'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'SmugmugImageExtractor'
		subcategory: 'image'
		archive_fmt: '{Image[ImageKey]}'
		pattern:     base_pattern + '(?:/[^/?#]+)+/i-([^/?#-]+)'
		example:     'https://USER.smugmug.com/PATH/i-ID'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SmugmugPathExtractor'
		subcategory: 'path'
		pattern:     base_pattern + '((?:/[^/?#a-fh-mo-z][^/?#]*)*)/?\$'
		example:     'https://USER.smugmug.com/PATH'
		new:         extractor.unported
	},
]
