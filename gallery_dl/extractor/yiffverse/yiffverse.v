// Copyright 2024-2026n Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://yiffverse.com/
module yiffverse

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?yiffverse\.com'

// site is what the classes have in common.
const site = Class{
	category:     'yiffverse'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}.{extension}'
	root:         'https://yiffverse.com'
}

pub const classes = [
	Class{
		...site
		name:        'YiffversePostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'https://yiffverse.com/post/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'YiffversePlaylistExtractor'
		subcategory:   'playlist'
		directory_fmt: ['{category}', '{playlist_id}']
		archive_fmt:   'p_{playlist_id}_{id}'
		pattern:       base_pattern + r'/playlist/(\d+)'
		example:       'https://yiffverse.com/playlist/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'YiffverseTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/(?:tag/([^/?#]+))?(?:/?\?([^#]+))?(?:$|#)'
		example:       'https://yiffverse.com/tag/TAG'
		new:           extractor.unported
	},
]
