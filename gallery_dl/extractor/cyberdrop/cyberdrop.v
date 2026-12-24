// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cyberdrop.cr/
module cyberdrop

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?cyberdrop\.(?:cr|me|to)'

// site is what the classes have in common.
const site = Class{
	category:     'cyberdrop'
	basecategory: 'lolisafe'
	archive_fmt:  '{album_id}_{id}'
	root:         'https://cyberdrop.cr'
}

pub const classes = [
	Class{
		...site
		name:          'CyberdropAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album_name} ({album_id})']
		pattern:       base_pattern + '/a/([^/?#]+)'
		example:       'https://cyberdrop.cr/a/ID'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'CyberdropMediaExtractor'
		subcategory: 'media'
		pattern:     base_pattern + '/[ef]/([^/?#]+)'
		example:     'https://cyberdrop.cr/f/ID'
		new:         extractor.unported
	},
]
