// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://architizer.com/
module architizer

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'architizer'
	root:     'https://architizer.com'
}

pub const classes = [
	Class{
		...site
		name:          'ArchitizerProjectExtractor'
		subcategory:   'project'
		directory_fmt: ['{category}', '{firm}', '{title}']
		archive_fmt:   '{gid}_{num}'
		pattern:       r'(?:https?://)?architizer\.com/projects/([^/?#]+)'
		example:       'https://architizer.com/projects/NAME/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ArchitizerFirmExtractor'
		subcategory: 'firm'
		pattern:     r'(?:https?://)?architizer\.com/firms/([^/?#]+)'
		example:     'https://architizer.com/firms/NAME/'
		new:         extractor.unported
	},
]
