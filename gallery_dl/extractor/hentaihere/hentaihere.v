// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hentaihere.com/
module hentaihere

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category: 'hentaihere'
	root:     'https://hentaihere.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:        'HentaihereChapterExtractor'
		category:    'hentaihere'
		archive_fmt: '{chapter_id}_{page}'
		root:        'https://hentaihere.com'
		pattern:     r'(?:https?://)?(?:www\.)?hentaihere\.com(/reader/\d+(?:-[^/?#]*)?/\d+|/m/S\d+/[^/?#]+())'
		example:     'https://hentaihere.com/reader/12345-TITLE/12345'
		new:         fn () Site {
			return &HentaihereChapter{}
		}
	},
	Class{
		...site
		name:             'HentaihereMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'HentaihereChapterExtractor'
		pattern:          r'(?:https?://)?(?:www\.)?hentaihere\.com(/(?:original|doujinshi)/(\d+)(?:-[^/?#]*)?|/m/S(\d+))'
		example:          'https://hentaihere.com/original/12345-TITLE'
		new:              fn () Site {
			return &HentaihereManga{}
		}
	},
]

fn manga_info(mut x extractor.Extractor, manga_id Value, page_ ?string) !Value {
	return x.cache('hentaihere._manga_info-${manga_id}', fn [mut x, manga_id, page_] () !Value {
		page := page_ or { x.request('${x.root}/original/${manga_id}')!.text() }

		jsonld := x.extract_jsonld(page)!.idx(0)!
		manga_url := jsonld.get('url').as_str('rsplit')!
		parts := text.rsplit(manga_url, '/', 2)
		if parts.len < 3 {
			return value.new_error('ValueError', 'not enough values to unpack (expected 3, got ${parts.len})')
		}
		_, _, slug := text.partition(parts[2], '-')
		mut authors := []Value{}
		for a in jsonld.get('author').or_(value.new_list()).iter()! {
			authors << a.at('name')!
		}

		return value.dict({
			'manga':       jsonld.get('name')
			'manga_id':    manga_id
			'manga_url':   v(manga_url)
			'manga_slug':  v(slug)
			'manga_cover': jsonld.get('image')
			'type':        v(parts[1])
			'author':      v(authors)
			'tags':        jsonld.get('genre')
			'lang':        jsonld.get('inLanguage')
			'manga_date':  v(dt.parse_iso(jsonld.get('dateModified')))
		})
	})!
}

struct HentaihereChapter {
	extractor.GalleryExtractor
mut:
	data Value
}

fn (mut x HentaihereChapter) setup() ! {
	legacy := x.has_group(1)
	x.page_url = x.root + x.group(0) + if legacy { '' } else { '/page-1' }
}

fn (mut x HentaihereChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x HentaihereChapter) metadata(page string) !Value {
	data := util.json_loads(text.extr(page, 'data-reader-data>', '<'))!
	x.data = data

	book := data.at('book')!
	number := book.at('chapter')!
	if !number.is_str() {
		return value.new_error('TypeError', 'expected string or bytes-like object')
	}
	mut chapter, mut minor := '0', ''
	if m := re.re(r'(\d+)(\S*)').search(number.s) {
		chapter, minor = m.group(1), m.group(2)
	}

	h1 := text.extr(page, '<h1', '</h1>')
	mut base := x.base()
	manga := manga_info(mut base, book.at('id')!, none)!
	_, _, chapter_id := text.rpartition(data.at('chapterUrl')!.as_str('rpartition')!, '/')
	return manga.merge(value.dict({
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(minor)
		'chapter_id':    v(text.parse_int(chapter_id))
		'title':         v(text.unescape(title_of(h1)))
	}))
}

// title_of is h1[h1.find(":", h1.find("apter"))+2:]
fn title_of(h1 string) string {
	start := h1.index('apter') or {
		// a position of -1 is that of the last character
		if h1.ends_with(':') { h1.len - 1 } else { h1.len }
	}
	colon := h1.index_after(':', start) or { return value.slice(h1, 1) }
	return value.slice(h1[colon..], 2)
}

fn (mut x HentaihereChapter) images(page string, emit Emit) ! {
	images := x.data.at('images')!
	sizes := x.data.at('sizes')!
	for idx, url in images.iter()! {
		size := sizes.idx(idx)!
		emit(extractor.image(url.str(), value.dict({
			'width':  size.idx(0)!
			'height': size.idx(1)!
		})))!
	}
}

struct HentaihereManga {
	extractor.MangaExtractor
}

fn (mut x HentaihereManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x HentaihereManga) chapters(page string) ![]Value {
	manga_id := text.parse_int(if x.group(1) != '' { x.group(1) } else { x.group(2) })
	mut base := x.base()
	manga := manga_info(mut base, v(manga_id), page)!

	mut latest := true
	mut results := []Value{}
	for opt in text.extract_iter(page, '<option value="', '/option>') {
		mut extr := text.extract_from(opt)
		chapter_id := text.parse_int(extr.get('', '"'))
		url := extr.get('data-read="', '"')
		chapter, sep, minor := text.partition(extr.get('>Chapter ', ' - '), '.')

		mut title := extr.get('', '<')
		if latest && title.ends_with(' (latest)') {
			title = title.trim_string_right(' (latest)')
			latest = false
		}

		results << extractor.chapter(url, manga.merge(value.dict({
			'chapter':       v(text.parse_int(chapter))
			'chapter_minor': v(sep + minor)
			'chapter_id':    v(chapter_id)
			'title':         v(text.unescape(title))
		})))
	}
	return results
}
