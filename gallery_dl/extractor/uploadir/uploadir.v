// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://uploadir.com/
module uploadir

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:         'UploadirFileExtractor'
		category:     'uploadir'
		subcategory:  'file'
		filename_fmt: '{filename} ({id}).{extension}'
		archive_fmt:  '{id}'
		root:         'https://uploadir.com'
		pattern:      r'(?:https?://)?uploadir\.com/(?:user/)?u(?:ploads)?/([^/?#]+)'
		example:      'https://uploadir.com/u/ID'
		new:          extractor.unported
	},
]
