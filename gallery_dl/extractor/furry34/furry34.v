// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://furry34.com/
module furry34

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?furry34\.com'

// site is what the classes have in common.
const site = Class{
	category:     'furry34'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}.{extension}'
	root:         'https://furry34.com'
}

pub const classes = [
	Class{
		...site
		name:        'Furry34PostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'https://furry34.com/post/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'Furry34PlaylistExtractor'
		subcategory:   'playlist'
		directory_fmt: ['{category}', '{playlist_id}']
		archive_fmt:   'p_{playlist_id}_{id}'
		pattern:       base_pattern + r'/playlists/view/(\d+)'
		example:       'https://furry34.com/playlists/view/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'Furry34TagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/(?:([^/?#]+))?(?:/?\?([^#]+))?(?:$|#)'
		example:       'https://furry34.com/TAG'
		new:           extractor.unported
	},
]
