// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tapas.io/
module tapas

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?tapas\.io'

// site is what the classes have in common.
const site = Class{
	category:       'tapas'
	directory_fmt:  ['{category}', '{series[title]}', '{id} {title}']
	filename_fmt:   '{num:>02}.{extension}'
	archive_fmt:    '{id}_{num}'
	root:           'https://tapas.io'
	cookies_domain: '.tapas.io'
}

pub const classes = [
	Class{
		...site
		name:        'TapasEpisodeExtractor'
		subcategory: 'episode'
		pattern:     base_pattern + r'/episode/(\d+)'
		example:     'https://tapas.io/episode/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TapasSeriesExtractor'
		subcategory: 'series'
		pattern:     base_pattern + '/series/([^/?#]+)'
		example:     'https://tapas.io/series/TITLE'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TapasCreatorExtractor'
		subcategory: 'creator'
		pattern:     base_pattern + '/(?!series|episode)([^/?#]+)'
		example:     'https://tapas.io/CREATOR'
		new:         extractor.unported
	},
]
