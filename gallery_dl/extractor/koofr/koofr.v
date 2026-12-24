// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://koofr.net/
module koofr

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'KoofrSharedExtractor'
		category:      'koofr'
		subcategory:   'shared'
		directory_fmt: ['{category}', '{post[title]} ({post[id]})', '{path:I}']
		filename_fmt:  '{num:>03} {filename} ({hash|id:[:8]}).{extension}'
		archive_fmt:   '{post[id]}_{path:J/}_{hash|id}'
		root:          'https://app.koofr.net'
		pattern:       r'(?:https?://)?(?:(?:app\.)?koofr\.(?:net|eu)/links/([\w-]+)|k00\.fr/(\w+))'
		example:       'https://app.koofr.net/links/UUID'
		new:           extractor.unported
	},
]
