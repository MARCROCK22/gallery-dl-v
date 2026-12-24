// Copyright 2024 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// noop extractor
module noop

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:     'NoopExtractor'
		category: 'noop'
		pattern:  '(?i)noo?p\$'
		example:  'noop'
		new:      extractor.unported
	},
]
