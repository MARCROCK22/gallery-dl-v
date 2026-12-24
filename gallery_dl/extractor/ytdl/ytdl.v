// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for sites supported by youtube-dl
module ytdl

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'YoutubeDLExtractor'
		category:      'ytdl'
		directory_fmt: ['{category}', '{subcategory}']
		filename_fmt:  '{title}-{id}.{extension}'
		archive_fmt:   '{extractor_key} {id}'
		pattern:       'ytdl:(.*)'
		example:       'ytdl:https://www.youtube.com/watch?v=abcdefghijk'
		new:           extractor.unported
	},
]
