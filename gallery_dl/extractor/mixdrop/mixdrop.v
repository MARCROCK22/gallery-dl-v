// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mixdrop.ag/
module mixdrop

import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { v }

pub const classes = [
	Class{
		name:         'MixdropFileExtractor'
		category:     'mixdrop'
		subcategory:  'file'
		filename_fmt: '{title} ({id}).{extension}'
		archive_fmt:  '{id}'
		root:         'https://mixdrop.ag'
		pattern:      r'(?:https?://)?(?:www\.)?m[1i]?xdrop\.(?:ag|com|net|top|bz|click)/[fe]/([^/?#]+)'
		example:      'https://mixdrop.ag/f/0123456789abcdef'
		new:          fn () Site {
			return &MixdropFile{}
		}
	},
]

struct MixdropFile {
	extractor.Extractor
}

fn (mut x MixdropFile) items() ! {
	fid := x.group(0)
	page := x.request('${x.root}/e/${fid}')!.text()
	packed, pos := text.extract(page, "}}return p}('", "'")
	words, end := text.extract(page, ",'", "'.split(", pos)
	if end == pos {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'split'")
	}
	if pos == 0 {
		return value.new_error('TypeError', "expected string or bytes-like object, got 'NoneType'")
	}
	txt := unpack(packed, words.split('|'))!

	data := text.nameext_from_name(text.extr(txt, '.vfile="', '"'), v({
		'id':     fid
		'title':  text.unescape(text.remove_html(text.extr(page, '<div class="title">', '</div>')))
		'poster': text.ensure_http_scheme(text.extr(txt, '.poster="', '"'))
	}))
	x.yield_directory(data)!
	x.yield_url(text.ensure_http_scheme(text.extr(txt, '.wurl="', '"')), data)!
}

// unpack puts the words of a packed script back in the place of their numbers.
fn unpack(packed string, words []string) !string {
	items := v(words)
	mut out := ''
	mut pos := 0
	for m in re.re(r'\b\w+\b').finditer(packed) {
		num := v(m.group(0)).to_int()!
		out += packed[pos..m.start()] + items.idx(int(num.int()))!.str()
		pos = m.end()
	}
	return out + packed[pos..]
}
