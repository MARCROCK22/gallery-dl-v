// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://manga.madokami.al/
module madokami

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, v }

pub const classes = [
	Class{
		name:          'MadokamiMangaExtractor'
		category:      'madokami'
		subcategory:   'manga'
		directory_fmt: ['{category}', '{manga}']
		archive_fmt:   '{chapter_id}'
		root:          'https://manga.madokami.al'
		pattern:       r'(?:https?://)?manga\.madokami\.al/Manga/(\w/\w{2}/\w{4}/.+)'
		example:       'https://manga.madokami.al/Manga/A/AB/ABCD/ABCDE_TITLE'
		new:           fn () Site {
			return &MadokamiManga{}
		}
	},
]

struct MadokamiManga {
	extractor.Extractor
}

fn (mut x MadokamiManga) items() ! {
	username, password := x.get_auth_info()!
	if username == '' {
		return exception.auth_required(['username & password'])
	}
	x.session.auth = http.new_basic_auth(username, password.str())

	page := x.request('${x.root}/Manga/${x.group(0)}')!.text()
	mut extr := text.extract_from(page)

	mut chapters := []Value{}
	for {
		cid := extr.get('<tr data-record="', '"')
		if cid == '' {
			break
		}
		chapters << value.dict({
			'chapter_id':     v(text.parse_int(cid))
			'path':           v(text.unescape(extr.get('href="', '"')))
			'chapter_string': v(text.unescape(extr.get('>', '<')))
			'size':           v(text.parse_bytes(extr.get('<td>', '</td>')))
			'date':           v(dt.parse_iso(text.strip(extr.get('<td>', '</td>'))))
		})
	}

	if x.config('chapter-reverse').truthy() {
		chapters.reverse_in_place()
	}

	x.kwdict.set('manga', text.unescape(extr.get('itemprop="name">', '<')))
	x.kwdict.set('year', text.parse_int(extr.get('itemprop="datePublished" content="', '-')))
	mut author := []string{}
	for i, part in text.split_html(extr.get('<p class="staff', '</p>')) {
		if i % 2 == 1 {
			author << part
		}
	}
	x.kwdict.set('author', author)
	x.kwdict.set('genre', text.split_html(extr.get('<h3>Genres</h3>', '</div>')))
	x.kwdict.set('tags', text.split_html(extr.get('<h3>Tags</h3>', '</div>')))
	x.kwdict.set('complete', text.lower(extr.get('span class="scanstatus">', '<')) == 'yes')

	search_chstr := re.re(r'(?i)((?:v(?:ol)?\.?\s*(\d+))(?:\s+ch?\.?\s*(\d+)(?:-(\d+))?)?)')
	search_chstr_min := re.re(r'(?i)(ch?\.?\s*(\d+)(?:-(\d+))?)')

	for ch in chapters {
		chstr := ch.at('chapter_string')!.str()
		if m := search_chstr.search(chstr) {
			ch.set('chapter_string', m.group(1))
			ch.set('volume', text.parse_int(m.group(2)))
			ch.set('chapter', text.parse_int(m.group(3)))
			ch.set('chapter_end', text.parse_int(m.group(4)))
		} else if m := search_chstr_min.search(chstr) {
			ch.set('chapter_string', m.group(1))
			ch.set('volume', 0)
			ch.set('chapter', text.parse_int(m.group(2)))
			ch.set('chapter_end', text.parse_int(m.group(3)))
		} else {
			ch.set('volume', 0)
			ch.set('chapter', 0)
			ch.set('chapter_end', 0)
		}

		url := x.root + ch.at('path')!.str()
		text.nameext_from_url(url, ch)

		x.yield_directory(ch)!
		x.yield_url(url, ch)!
	}
}
