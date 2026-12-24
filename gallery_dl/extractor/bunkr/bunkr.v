// Copyright 2022-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://bunkr.si/
module bunkr

import gallery_dl.extractor { Class }

const base_pattern = r'(?:bunkr:(?:https?://)?([^/?#]+)|(?:https?://)?(?:app\.)?(bunkr+\.(?:s[kiu]|c[ir]|fi|p[hks]|ru|la|is|to|a[cx]|black|cat|media|red|site|ws|org)))'

// site is what the classes have in common.
const site = Class{
	category:     'bunkr'
	basecategory: 'lolisafe'
	archive_fmt:  '{album_id}_{id|id_url|slug}'
	root:         'https://bunkr.si'
}

pub const classes = [
	Class{
		...site
		name:          'BunkrAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album_name} ({album_id})']
		pattern:       base_pattern + '/a/([^/?#]+)'
		example:       'https://bunkr.si/a/ID'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'BunkrMediaExtractor'
		subcategory: 'media'
		pattern:     base_pattern + '(/[fvid]/[^/?#]+)'
		example:     'https://bunkr.si/f/FILENAME'
		new:         extractor.unported
	},
]
