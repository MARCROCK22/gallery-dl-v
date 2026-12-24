// Copyright 2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://itch.io/
module itchio

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'ItchioGameExtractor'
		category:      'itchio'
		subcategory:   'game'
		directory_fmt: ['{category}', '{user[name]}']
		filename_fmt:  '{game[title]} ({id}).{extension}'
		archive_fmt:   '{id}'
		root:          'https://itch.io'
		pattern:       r'(?:https?://)?(\w+)\.itch\.io/([\w-]+)'
		example:       'https://USER.itch.io/GAME'
		new:           extractor.unported
	},
]
