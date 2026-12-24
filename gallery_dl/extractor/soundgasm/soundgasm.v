// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://soundgasm.net/
module soundgasm

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?soundgasm\.net/u(?:ser)?'

// site is what the classes have in common.
const site = Class{
	category:         'soundgasm'
	directory_fmt:    ['{category}', '{user}']
	filename_fmt:     '{title}.{extension}'
	archive_fmt:      '{user}_{slug}'
	root:             'https://soundgasm.net'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'SoundgasmAudioExtractor'
		subcategory: 'audio'
		pattern:     base_pattern + '/([^/?#]+)/([^/?#]+)'
		example:     'https://soundgasm.net/u/USER/TITLE'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SoundgasmUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/([^/?#]+)/?\$'
		example:     'https://soundgasm.net/u/USER'
		new:         extractor.unported
	},
]
