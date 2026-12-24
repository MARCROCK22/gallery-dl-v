// Copyright 2016-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://downloads.khinsider.com/
module khinsider

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'KhinsiderSoundtrackExtractor'
		category:      'khinsider'
		subcategory:   'soundtrack'
		directory_fmt: ['{category}', '{album[name]}']
		archive_fmt:   '{filename}.{extension}'
		root:          'https://downloads.khinsider.com'
		pattern:       r'(?:https?://)?downloads\.khinsider\.com/game-soundtracks/album/([^/?#]+)'
		example:       'https://downloads.khinsider.com/game-soundtracks/album/TITLE'
		new:           extractor.unported
	},
]
