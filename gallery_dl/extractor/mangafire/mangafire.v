// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangafire.to/
module mangafire

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?mangafire\.to'

// site is what the classes have in common.
const site = Class{
	category: 'mangafire'
	root:     'https://mangafire.to'
}

pub const classes = [
	Class{
		...site
		name:          'MangafireChapterExtractor'
		subcategory:   'chapter'
		directory_fmt: ['{category}', '{manga}',
			'{volume:?v/ />02}{chapter:?c//>03}{chapter_minor:?//}{title:?: //}']
		filename_fmt:  '{manga}{volume:?_v//>02}{chapter:?_c//>03}{chapter_minor:?//}_{page:>03}.{extension}'
		archive_fmt:   '{manga_id}_{chapter_id}_{page}'
		enum_key:      'page'
		pattern:       base_pattern + r'/(?:title|manga)/(\w+)[\w-]*/(chapter|volume)/(\d+)'
		example:       'https://mangafire.to/title/ID-MANGA/chapter/123'
		new:           fn () Site {
			return &MangafireChapter{}
		}
	},
	Class{
		...site
		name:             'MangafireMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangafireChapterExtractor'
		pattern:          base_pattern + r'/(?:title|manga)/(\w+)'
		example:          'https://mangafire.to/title/ID-MANGA'
		new:              fn () Site {
			return &MangafireManga{}
		}
	},
]

// pop is `data.pop(key)`, which raises a KeyError.
fn pop(data Value, key string) !Value {
	val := data.at(key)!
	data.delete(key)
	return val
}

// titles is `[t["title"] for t in data.pop(key) or ()]`.
fn titles(data Value, key string) !Value {
	res := value.new_list()
	items := pop(data, key)!
	if items.truthy() {
		for item in items.iter()! {
			res.push(item.at('title')!)
		}
	}
	return res
}

fn cached_manga_info(mut x extractor.Extractor, manga_id string) !Value {
	return x.cache('mangafire._manga_info-${manga_id}', fn [mut x, manga_id] () !Value {
		return manga_info(mut x, manga_id)!
	})!
}

fn manga_info(mut x extractor.Extractor, manga_id string) !Value {
	manga := request_api(mut x, '/titles/' + manga_id, value.none_)!.at('data')!

	manga.set('manga', pop(manga, 'title')!)
	manga.set('manga_id', pop(manga, 'id')!)
	manga.set('manga_hid', pop(manga, 'hid')!)
	manga.set('manga_slug', pop(manga, 'slug')!)
	manga.set('manga_titles', pop(manga, 'altTitles')!)
	manga.set('cover', pop(manga, 'poster')!.at('large')!)
	synopsis := pop(manga, 'synopsisHtml')!
	manga.set('description', if synopsis.is_str() {
		text.unescape(text.remove_html(synopsis.s))
	} else {
		''
	})
	manga.set('author', titles(manga, 'authors')!)
	manga.set('artist', titles(manga, 'artists')!)
	manga.set('themes', titles(manga, 'themes')!)
	manga.set('tags', titles(manga, 'genres')!)
	manga.set('demographic', titles(manga, 'demographics')!)

	return manga
}

fn chapter_info(info Value) !Value {
	number := info.at('number')!
	chapter_string := number.str()
	typ := info.get('type')
	official := text.lower(typ.as_str('lower')!) == 'official'

	if typ.s == 'volume' {
		return value.dict({
			'volume':         number
			'volume_id':      info.get_or('id', 0)
			'chapter':        v(0)
			'chapter_minor':  v('')
			'chapter_string': v(chapter_string)
			'chapter_id':     info.get_or('id', 0)
			'chapter_type':   typ
			'official':       v(official)
			'title':          info.get('name')
			'lang':           info.get('language')
		})
	}

	chapter, sep, minor := text.partition(chapter_string, '.')
	return value.dict({
		'chapter':        v(text.parse_int(chapter))
		'chapter_minor':  v(sep + minor)
		'chapter_string': v(chapter_string)
		'chapter_id':     info.get_or('id', 0)
		'chapter_type':   typ
		'official':       v(official)
		'title':          info.get('name')
		'lang':           info.get('language')
		'date':           v(dt.parse_ts(info.get('createdAt')))
	})
}

fn request_api(mut x extractor.Extractor, path string, params Value) !Value {
	endpoint := if params.is_none() {
		'${path}?vrf=${generate_vrf(path)}'
	} else {
		query := '${path}?${text.build_query(params)}'
		'${query}&vrf=${generate_vrf(query)}'
	}
	return x.request_json('${x.root}/api${endpoint}',
		headers: {
			'Accept':           'application/json'
			'X-Requested-With': 'XMLHttpRequest'
		}
	)!
}

struct MangafireChapter {
	extractor.GalleryExtractor
mut:
	pages Value
}

fn (mut x MangafireChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x MangafireChapter) metadata(_ string) !Value {
	manga_id, typ, chapter_id := x.group(0), x.group(1), x.group(2)

	mut base := x.base()
	ch := x.chapter('/${typ}s/${chapter_id}') or { return exception.not_found('chapter') }

	return cached_manga_info(mut base, manga_id)!.merge(chapter_info(ch)!)
}

// chapter gets the data of a chapter, and its pages.
fn (mut x MangafireChapter) chapter(endpoint string) !Value {
	mut base := x.base()
	ch := request_api(mut base, endpoint, value.none_)!.at('data')!
	x.pages = pop(ch, 'pages')!
	return ch
}

fn (mut x MangafireChapter) images(_ string, emit Emit) ! {
	for page in x.pages.iter()! {
		emit(extractor.image(pop(page, 'url')!.str(), page))!
	}
}

struct MangafireManga {
	extractor.MangaExtractor
}

fn (mut x MangafireManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x MangafireManga) chapters(_ string) ![]Value {
	mut x_ := x.base()
	manga_id := x.group(0)
	manga := cached_manga_info(mut x_, manga_id)!
	base := '${x.root}${manga.at('url')!}/chapter/'

	endpoint := '/titles/${manga_id}/chapters'
	// for VRF generation,
	// query parameters MUST be in lexicographical order
	params := value.dict({
		'language': x.config('lang').or_(v('en'))
		'limit':    v('200')
		'order':    v('desc')
		'page':     v(1)
		'sort':     v('number')
	})

	mut results := []Value{}
	for {
		data := request_api(mut x_, endpoint, params)!

		for ch in data.at('items')!.iter()! {
			results << extractor.chapter(base + ch.at('id')!.str(), manga.merge(chapter_info(ch)!))
		}

		has_next := data.at('meta', 'hasNext') or { break }
		if !has_next.truthy() {
			break
		}

		params.set('page', params.at('page')!.int() + 1)
	}
	return results
}
