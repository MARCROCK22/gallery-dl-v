// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://rule34.world/ and https://rule34.xyz/
module rule34xyz

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?rule34\.(xyz|world)'

// site is what the classes have in common.
const site = Class{
	category:     'rule34xyz'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}.{extension}'
	root:         'https://rule34.xyz'
}

pub const classes = [
	Class{
		...site
		name:        'Rule34xyzPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'https://rule34.xyz/post/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'Rule34xyzPlaylistExtractor'
		subcategory:   'playlist'
		directory_fmt: ['{category}', '{playlist_id}']
		archive_fmt:   'p_{playlist_id}_{id}'
		pattern:       base_pattern + r'/playlists/view/(\d+)'
		example:       'https://rule34.xyz/playlists/view/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'Rule34xyzTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + '/([^/?#]+)\$'
		example:       'https://rule34.xyz/TAG'
		new:           extractor.unported
	},
]
