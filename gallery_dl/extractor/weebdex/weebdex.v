// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://weebdex.org/
module weebdex

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?weebdex\.org'

// site is what the classes have in common.
const site = Class{
	category:         'weebdex'
	root:             'https://weebdex.org'
	request_interval: '0.2'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:             'WeebdexChapterExtractor'
		category:         'weebdex'
		archive_fmt:      '{chapter_id}_{version}_{page}'
		root:             'https://weebdex.org'
		request_interval: '0.2'
		pattern:          base_pattern + r'/chapter/(\w+)'
		example:          'https://weebdex.org/chapter/ID/PAGE'
		new:              fn () Site {
			return &WeebdexChapter{}
		}
	},
	Class{
		...site
		name:             'WeebdexMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'WeebdexChapterExtractor'
		reverse:          false
		pattern:          base_pattern + r'/title/(\w+)(?:/[^/?#]+/?\?([^#]+))?'
		example:          'https://weebdex.org/title/ID/SLUG'
		new:              fn () Site {
			return &WeebdexManga{}
		}
	},
]

const root_api = 'https://api.weebdex.org'

fn headers_api(x &extractor.Extractor) map[string]string {
	return {
		'Referer':        x.root + '/'
		'Origin':         x.root
		'Sec-Fetch-Dest': 'empty'
		'Sec-Fetch-Mode': 'cors'
		'Sec-Fetch-Site': 'same-site'
	}
}

fn manga_info(mut x extractor.Extractor, mid string) !Value {
	return x.cache('weebdex._manga_info-${mid}', fn [mut x, mid] () !Value {
		return extract_manga(mut x, mid)!
	})!
}

fn extract_manga(mut x extractor.Extractor, mid string) !Value {
	manga := x.request_json('${root_api}/manga/${mid}', headers: headers_api(x))!
	rel := manga.at('relationships')!
	date := v(dt.parse_iso(manga.get('created_at')))

	mut tags := []string{}
	for t in get(rel, 'tags')!.arr() {
		tags << '${t.at('group')!}:${t.at('name')!}'
	}
	return value.dict({
		'manga':       manga.get('title')
		'manga_id':    manga.get('id')
		'manga_date':  date
		'year':        manga.get('year')
		'status':      manga.get('status')
		'origin':      manga.get('language')
		'description': manga.get('description')
		'demographic': manga.get('demographic')
		'tags':        v(tags)
		'author':      names(get(rel, 'authors')!)!
		'artist':      names(get(rel, 'artists')!)!
	})
}

// get is rel.get(key): an AttributeError when there are no relationships.
fn get(rel Value, key string) !Value {
	if !rel.is_dict() {
		return value.new_error('AttributeError',
			"'${rel.type_name()}' object has no attribute 'get'")
	}
	return rel.get(key)
}

// names is [e["name"] for e in entries or ()].
fn names(entries Value) !Value {
	res := value.new_list()
	for e in entries.arr() {
		res.push(e.at('name')!)
	}
	return res
}

// split_chapter is chapter.partition("."), or no chapter when that is not a string.
fn split_chapter(data Value) (string, string) {
	chapter := data.get('chapter')
	if !chapter.is_str() {
		return '', ''
	}
	number, sep, minor := text.partition(chapter.s, '.')
	return number, sep + minor
}

struct WeebdexChapter {
	extractor.GalleryExtractor
mut:
	data Value
}

fn (mut x WeebdexChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x WeebdexChapter) metadata(_ string) !Value {
	cid := x.group(0)
	mut base := x.base()
	data := x.request_json('${root_api}/chapter/${cid}', headers: headers_api(base))!
	x.data = data

	rel := data.at('relationships')!
	data.delete('relationships')
	chapter, minor := split_chapter(data)

	return manga_info(mut base, rel.at('manga', 'id')!.str())!.merge(value.dict({
		'title':         data.get_or('title', '')
		'version':       data.get_or('version', 0)
		'volume':        v(text.parse_int(data.get('volume')))
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(minor)
		'chapter_id':    v(cid)
		'date':          v(dt.parse_iso(data.get('created_at')))
		'date_updated':  v(dt.parse_iso(data.get('updated_at')))
		'lang':          data.get('language')
		'uploader':      if rel.has('uploader') { rel.at('uploader', 'name')! } else { v('') }
		'group':         names(rel.get('groups'))!
	}))
}

fn (mut x WeebdexChapter) images(_ string, emit Emit) ! {
	data := x.data
	base := '${data.at('node')!}/data/${data.at('id')!}/'

	data_saver := x.config('data-saver', v(false)).truthy()
	pages := data.at(if data_saver { 'data_optimized' } else { 'data' })!
	original := !data_saver

	for page in pages.iter()! {
		emit(extractor.image(base + page.at('name')!.str(), value.dict({
			'width':    page.at('dimensions')!.idx(0)!
			'height':   page.at('dimensions')!.idx(1)!
			'original': v(original)
		})))!
	}
}

struct WeebdexManga {
	extractor.MangaExtractor
}

fn (mut x WeebdexManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x WeebdexManga) chapters(page string) ![]Value {
	mid, qs := x.group(0), x.group(1)

	params := text.parse_query(qs)
	params.setdefault('limit', 100)
	params.setdefault('order', 'asc')
	if !params.has('tlang') {
		params.set('tlang', x.config('lang', v('en')))
	}

	url := '${root_api}/manga/${mid}/chapters'
	base_url := x.root + '/chapter/'
	mut base := x.base()
	manga := manga_info(mut base, mid)!
	mut results := []Value{}

	for {
		data := x.request_json(url, params: params, headers: headers_api(base))!

		for ch in data.at('data')!.iter()! {
			chapter, minor := split_chapter(ch)
			ch.set('volume', text.parse_int(ch.get('volume')))
			ch.set('chapter', text.parse_int(chapter))
			ch.set('chapter_minor', minor)
			ch.update(manga)
			results << extractor.chapter(base_url + ch.at('id')!.str(), ch)
		}

		total, num := data.at('total')!, data.at('page')!
		limit := params.at('limit')!
		if limit.is_str() {
			// A 'limit' of the URL is a string, and Python repeats it 'page' times.
			return value.new_error('TypeError',
				"'<=' not supported between instances of 'int' and 'str'")
		}
		if total.int() <= num.int() * limit.int() {
			break
		}
		params.set('page', num.int() + 1)
	}

	return results
}
