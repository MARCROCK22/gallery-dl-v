// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangataro.org/
module mangataro

import gallery_dl.dt
import gallery_dl.expr
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?mangataro\.org'

// site is what the classes have in common.
const site = Class{
	category: 'mangataro'
	root:     'https://mangataro.org'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangataroChapterExtractor'
		category: 'mangataro'
		root:     'https://mangataro.org'
		pattern:  base_pattern + r'(/read/([^/?#]+)/(?:[^/?#]*-)?(\d+))'
		example:  'https://mangataro.org/read/MANGA/ch123-12345'
		new:      fn () Site {
			return &MangataroChapter{}
		}
	},
	Class{
		...site
		name:             'MangataroMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangataroChapterExtractor'
		pattern:          base_pattern + '/manga/([^/?#]+)'
		example:          'https://mangataro.org/manga/MANGA'
		new:              fn () Site {
			return &MangataroManga{}
		}
	},
]

fn manga_info(mut x extractor.Extractor, slug string) !Value {
	return x.cache('mangataro._manga_info-${slug}', fn [mut x, slug] () !Value {
		return extract_manga(mut x, slug)!
	})!
}

fn extract_manga(mut x extractor.Extractor, slug string) !Value {
	page := x.request('${x.root}/manga/${slug}')!.text()
	manga := x.extract_jsonld(page)!

	mut name, _, _ := text.rpartition(manga.at('name')!.as_str('rpartition')!, ' | ')
	name, _, _ = text.rpartition(name, ' ')
	return value.dict({
		'manga':       v(name)
		'manga_id':    v(text.extr(page, 'data-manga-id="', '"'))
		'manga_url':   manga.at('url')!
		'cover':       manga.at('image')!
		'author':      v(manga.at('author', 'name')!.as_str('split')!.split(', '))
		'genre':       manga.at('genre')!
		'status':      manga.at('status')!
		'description': v(text.unescape(text.extr(page, 'id="description-content-tab">', '</div></div>')))
		'tags':        v(text.split_html(text.extr(page, '>Genres</h4>', '</div>')))
		'publisher':   v(text.remove_html(text.extr(page, '>Serialization</h4>', '</div>')))
	})
}

struct MangataroChapter {
	extractor.GalleryExtractor
}

fn (mut x MangataroChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x MangataroChapter) metadata(page string) !Value {
	slug, chapter_id := x.group(1), x.group(2)
	comic := x.extract_jsonld(page)!.at('@graph')!.idx(0)!
	position := comic.at('position')!
	chapter := position.to_int()!
	if !position.is_number() {
		return value.new_error('TypeError',
			"unsupported operand type(s) for -: '${position.type_name()}' and 'int'")
	}
	minor := position.f64() - chapter.f64()
	desc := comic.at('description')!.as_str('split')!.split_nth(' - ', 4)

	mut base := x.base()
	return manga_info(mut base, slug)!.merge(value.dict({
		'title':         v(if desc.len > 3 { desc[1] } else { '' })
		'chapter':       chapter
		'chapter_minor': v(if minor != 0 {
			v(expr.round_float(minor, 5)!).str()[1..]
		} else {
			''
		})
		'chapter_id':    v(text.parse_int(chapter_id))
		'chapter_url':   comic.at('url')!
		'date':          v(dt.parse_iso(comic.at('datePublished')!))
		'date_updated':  v(dt.parse_iso(comic.at('dateModified')!))
	}))
}

fn (mut x MangataroChapter) images(page string, emit Emit) ! {
	url := '${x.root}/auth/chapter-content?chapter_id=${x.group(2)}'
	data := x.request_json(url)!
	for src in data.at('images')!.iter()! {
		emit(extractor.image(src.str()))!
	}
}

struct MangataroManga {
	extractor.MangaExtractor
}

fn (mut x MangataroManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x MangataroManga) chapters(_ string) ![]Value {
	mut base := x.base()
	manga := manga_info(mut base, x.group(0))!

	url := x.root + '/auth/manga-chapters'
	params := value.dict({
		'manga_id': manga.at('manga_id')!
		'offset':   v(0)
		'limit':    v(500) // values higher than 500 have no effect
		'order':    v('DESC')
	})
	headers := {
		'Referer':        manga.at('manga_url')!.str()
		'Sec-Fetch-Dest': 'empty'
		'Sec-Fetch-Mode': 'cors'
		'Sec-Fetch-Site': 'same-origin'
	}

	mut results := []Value{}
	for {
		update_params(params)!
		data := x.request_json(url, params: params, headers: headers)!

		for ch in data.at('chapters')!.iter()! {
			chapter, sep, minor := text.partition(ch.at('chapter')!.as_str('partition')!, '.')
			chapter_url := ch.at('url')!.str()
			info := manga.merge(value.dict({
				'chapter_id': v(text.parse_int(ch.pop('id')))
			}))
			info.update(ch)
			info.set('chapter', text.parse_int(chapter))
			info.set('chapter_minor', if sep != '' { '.' + minor } else { '' })
			results << extractor.chapter(chapter_url, info)
		}

		if !data.get('has_more').truthy() {
			break
		}
		params.set('offset', params.at('offset')!.int() +
			data.get('limit').or_(params.at('limit')!).int())
	}
	return results
}

fn update_params(params Value) ! {
	// adapted from dazedcat19/FMD2
	// https://github.com/dazedcat19/FMD2/blob/master/lua/modules/MangaTaro.lua
	ts := i64(dt.time())
	if params.has('_ts') && params.at('_ts')!.int() == ts {
		return
	}
	t := dt.from_ts(ts)!
	secret := '${ts}mng_ch_${t.year:04}${t.month:02}${t.day:02}${t.hour:02}'
	params.set('_t', util.md5(secret)[..16])
	params.set('_ts', ts)
}
