// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://rule34vault.com/
module rule34vault

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?rule34vault\.com'

// site is what the classes have in common.
const site = Class{
	category:     'rule34vault'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}.{extension}'
	root:         'https://rule34vault.com'
}

pub const classes = [
	Class{
		...site
		name:        'Rule34vaultPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'https://rule34vault.com/post/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'Rule34vaultPlaylistExtractor'
		subcategory:   'playlist'
		directory_fmt: ['{category}', '{playlist_id}']
		archive_fmt:   'p_{playlist_id}_{id}'
		pattern:       base_pattern + r'/playlists/view/(\d+)'
		example:       'https://rule34vault.com/playlists/view/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'Rule34vaultTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + '/(?!p(?:ost|laylists)/)([^/?#]+)'
		example:       'https://rule34vault.com/TAG'
		new:           extractor.unported
	},
]
