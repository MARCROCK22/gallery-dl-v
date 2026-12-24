// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hentai2read.com/
module hentai2read

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category: 'hentai2read'
	root:     'https://hentai2read.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:        'Hentai2readChapterExtractor'
		category:    'hentai2read'
		archive_fmt: '{chapter_id}_{page}'
		root:        'https://hentai2read.com'
		pattern:     r'(?:https?://)?(?:www\.)?hentai2read\.com(/reader/\d+(?:-[^/?#]*)?/\d+)'
		example:     'https://hentai2read.com/reader/12345-TITLE/12345'
		new:         fn () Site {
			return &Hentai2readChapter{}
		}
	},
	Class{
		...site
		name:             'Hentai2readMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'Hentai2readChapterExtractor'
		pattern:          r'(?:https?://)?(?:www\.)?hentai2read\.com(/((?:original|doujinshi)/\d+(?:-[^/?#]*)?|[^/?#]+))'
		example:          'https://hentai2read.com/original/12345-TITLE/'
		new:              fn () Site {
			return &Hentai2readManga{}
		}
	},
]

fn manga_info(mut x extractor.Extractor, manga_id Value, page_ ?string) !Value {
	return x.cache('hentai2read._manga_info-${manga_id}', fn [mut x, manga_id, page_] () !Value {
		page := page_ or { x.request('${x.root}/original/${manga_id}')!.text() }

		data := extract_data(page)!
		book := data.at('book')!
		jsonld := data.get('jsonLd').idx(0)!
		manga_url := book.get('url').or_(v('')).to_str()!

		mut authors := []Value{}
		for a in jsonld.get('author').or_(value.new_list()).iter()! {
			authors << a.at('name')!
		}
		return value.dict({
			'manga':       book.get('title')
			'manga_id':    book.get('id')
			'manga_url':   v(x.root + manga_url)
			'manga_slug':  v(manga_url[(manga_url.index('-') or { -1 }) + 1..])
			'manga_cover': book.get('cover')
			'description': book.get('description')
			'type':        book.at('type')!.at('label')!
			'status':      book.at('status')!.at('label')!
			'author':      v(authors)
			'tags':        jsonld.get('genre')
			'lang':        jsonld.get('inLanguage')
			'manga_date':  v(dt.parse_iso(jsonld.get('dateModified')))
		})
	})!
}

fn extract_data(page string) !Value {
	return util.json_loads(text.extr(page, 'data-page="app" type="application/json">', '<'))!.at('props')!
}

struct Hentai2readChapter {
	extractor.GalleryExtractor
mut:
	data Value
}

fn (mut x Hentai2readChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Hentai2readChapter) metadata(page string) !Value {
	data := extract_data(page)!
	x.data = data
	ch := data.at('chapter')!
	chapter, sep, minor := text.partition(ch.at('number')!.as_str('partition')!, '.')
	mut base := x.base()
	manga := manga_info(mut base, data.at('book', 'id')!, none)!
	_, _, title := text.partition(ch.at('label')!.as_str('partition')!, ': ')
	return manga.merge(value.dict({
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(sep + minor)
		'chapter_id':    ch.at('id')!
		'title':         v(title)
	}))
}

fn (mut x Hentai2readChapter) images(page string, emit Emit) ! {
	for url in x.data.at('images')!.iter()! {
		emit(extractor.image(url.str()))!
	}
}

struct Hentai2readManga {
	extractor.MangaExtractor
}

fn (mut x Hentai2readManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x Hentai2readManga) chapters(page string) ![]Value {
	data := extract_data(page)!
	mut base := x.base()
	manga := manga_info(mut base, data.at('book', 'id')!, page)!

	mut results := []Value{}
	for ch in data.at('chapters')!.iter()! {
		chapter, sep, minor := text.partition(ch.at('number')!.as_str('partition')!, '.')
		results << extractor.chapter(x.root + ch.at('url')!.to_str()!, ch.merge(manga).merge(value.dict({
			'chapter':       v(text.parse_int(chapter))
			'chapter_minor': v(sep + minor)
			'chapter_id':    ch.at('id')!
			'date':          v(dt.parse(ch.at('date')!, '%b %d, %Y'))
		})))
	}
	return results
}
