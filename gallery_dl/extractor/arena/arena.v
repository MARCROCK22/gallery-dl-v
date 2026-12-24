// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractor for https://are.na/
module arena

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'ArenaChannelExtractor'
		category:      'arena'
		subcategory:   'channel'
		directory_fmt: ['{category}', '{user[full_name]} ({user[id]})',
			'{channel[title]} ({channel[id]})']
		filename_fmt:  '{num:>03}{block[id]:? //}.{extension}'
		archive_fmt:   '{channel[id]}/{block[id]}'
		root:          'https://are.na'
		pattern:       r'(?:https?://)?(?:www\.)?are\.na/[^/?#]+/([^/?#]+)'
		example:       'https://are.na/evan-collins-1522646491/cassette-futurism'
		new:           extractor.unported
	},
]
