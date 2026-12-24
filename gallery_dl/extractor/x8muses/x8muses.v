// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://comics.8muses.com/
module x8muses

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          '_8musesAlbumExtractor'
		category:      '8muses'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album[path]:I}']
		filename_fmt:  '{page:>03}.{extension}'
		archive_fmt:   '{hash}'
		root:          'https://comics.8muses.com'
		pattern:       r'(?:https?://)?(?:comics\.|www\.)?8muses\.com(/comics/album/[^?#]+)(\?[^#]+)?'
		example:       'https://comics.8muses.com/comics/album/PATH/TITLE'
		new:           extractor.unported
	},
]
