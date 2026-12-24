// Copyright 2015-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Recursive extractor
module recursive

import os
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { new_dict }

pub const classes = [
	Class{
		name:     'RecursiveExtractor'
		category: 'recursive'
		pattern:  'r(?:ecursive)?:'
		example:  'recursive:https://pastebin.com/raw/FLwrCYsT'
		new:      fn () Site {
			return &Recursive{}
		}
	},
]

// Recursive is the extractor that fetches URLs from a remote or local source.
struct Recursive {
	extractor.Extractor
}

fn (mut x Recursive) items() ! {
	_, _, url := text.partition(x.url, ':')

	page := if url.starts_with('file://') {
		path := url[7..]
		data := os.read_bytes(path) or { return value.os_error(err.code(), path) }
		text.decode_utf8(data)!
	} else {
		x.request(text.ensure_http_scheme(url))!.text()
	}

	for match_ in re.re(r'https?://[^\s"\x27]+').finditer(page) {
		x.yield_queue(match_.group(0), new_dict())!
	}
}
