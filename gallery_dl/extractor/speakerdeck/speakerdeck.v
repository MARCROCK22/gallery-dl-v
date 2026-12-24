// Copyright 2020 Leonardo Taccari
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://speakerdeck.com/
module speakerdeck

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'SpeakerdeckPresentationExtractor'
		category:      'speakerdeck'
		subcategory:   'presentation'
		directory_fmt: ['{category}', '{user}']
		filename_fmt:  '{presentation}-{num:>02}.{extension}'
		archive_fmt:   '{presentation}_{num}'
		root:          'https://speakerdeck.com'
		pattern:       r'(?:https?://)?(?:www\.)?speakerdeck\.com/([^/?#]+)/([^/?#]+)'
		example:       'https://speakerdeck.com/USER/PRESENTATION'
		new:           extractor.unported
	},
]
