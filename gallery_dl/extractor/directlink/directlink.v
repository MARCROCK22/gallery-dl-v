// Copyright 2017-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Direct link handling
module directlink

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, new_dict, v }

pub const classes = [
	Class{
		name:         'DirectlinkExtractor'
		category:     'directlink'
		filename_fmt: '{domain}/{path}/{filename}.{extension}'
		archive_fmt:  '{domain}/{path}/{filename}.{extension}'
		pattern:      r'(?i)https?://(?P<domain>[^/?#]+)/(?P<path>[^?#]+\.(?:jpe?g|jpe|png|gif|bmp|svg|web[mp]|avif|heic|psd|mp4|m4v|mov|mkv|og[gmv]|wav|mp3|opus|zip|rar|7z|pdf|swf))(?:\?(?P<query>[^#]*))?(?:#(?P<fragment>.*))?$'
		example:      'https://en.wikipedia.org/static/images/project-logos/enwiki.png'
		new:          fn () Site {
			return &Directlink{}
		}
	},
]

// Directlink is the extractor for direct links to images and other media files.
struct Directlink {
	extractor.Extractor
mut:
	data Value
}

fn (mut x Directlink) setup() ! {
	x.data = new_dict()
	for i, name in ['domain', 'path', 'query', 'fragment'] {
		x.data.set(name, if x.has_group(i) { v(x.group(i)) } else { value.none_ })
	}
	x.set_category(x.cls.category, text.rsplit(x.group(0), '.', 2)#[-2..].join('.'))
}

fn (mut x Directlink) items() ! {
	data := x.data
	for key, val in data.items() {
		if val.truthy() {
			data.set(key, text.unquote(val.s))
		}
	}

	path, _, name := text.rpartition(data.get('path').s, '/')
	data.set('path', path)
	filename, _, ext := text.rpartition(name, '.')
	data.set('filename', filename)
	data.set('extension', text.lower(ext))
	data.set('_http_headers', value.dict({
		'Referer': value.bytes(latin1(x.url))
	}))

	x.yield_directory(data)!
	x.yield_url(x.url, data)!
}

// latin1 is `s.encode("latin-1", "ignore")`.
fn latin1(s string) []u8 {
	return s.runes().filter(it < 0x100).map(u8(it))
}
