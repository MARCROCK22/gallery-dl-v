// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://webmshare.com/
module webmshare

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:         'WebmshareVideoExtractor'
		category:     'webmshare'
		subcategory:  'video'
		filename_fmt: '{id}{title:? //}.{extension}'
		archive_fmt:  '{id}'
		root:         'https://webmshare.com'
		pattern:      r'(?:https?://)?(?:s\d+\.)?webmshare\.com/(?:play/|download-webm/)?(\w{3,})'
		example:      'https://webmshare.com/_ID_'
		new:          extractor.unported
	},
]
