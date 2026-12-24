// Copyright 2015-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Recursive extractor
module recursive

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:     'RecursiveExtractor'
		category: 'recursive'
		pattern:  'r(?:ecursive)?:'
		example:  'recursive:https://pastebin.com/raw/FLwrCYsT'
		new:      extractor.unported
	},
]
