// Copyright 2024 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// noop extractor
module noop

import gallery_dl.extractor { Class, Site }

pub const classes = [
	Class{
		name:     'NoopExtractor'
		category: 'noop'
		pattern:  '(?i)noo?p\$'
		example:  'noop'
		new:      fn () Site {
			return &Noop{}
		}
	},
]

struct Noop {
	extractor.Extractor
}

fn (mut x Noop) items() ! {
	// Save cookies manually, since it happens automatically only after
	// extended extractor initialization, i.e. Message.Directory, which
	// itself might cause some unintended effects.
	if x.cookies.len() > 0 {
		x.cookies_store()
	}
	x.yield_noop()!
}
