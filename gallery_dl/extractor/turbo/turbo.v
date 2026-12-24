// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://turbo.cr/
module turbo

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:(?:www\.)?turbo(?:vid)?\.cr|saint\d*\.(?:su|pk|cr|to))'

// site is what the classes have in common.
const site = Class{
	category:     'turbo'
	basecategory: 'lolisafe'
	archive_fmt:  '{album_id}_{id}'
	root:         'https://turbo.cr'
}

pub const classes = [
	Class{
		...site
		name:          'TurboAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album_name} ({album_id})']
		pattern:       base_pattern + '/a/([^/?#]+)'
		example:       'https://turbo.cr/a/ID'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'TurboMediaExtractor'
		subcategory: 'media'
		pattern:     base_pattern + '/(?:embe)?[dv]/([^/?#]+)'
		example:     'https://turbo.cr/embed/ID'
		new:         extractor.unported
	},
]
