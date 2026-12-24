// Copyright 2015-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangapark.net/
module mangapark

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { DateTime, Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?(?:(?:manga|comic|read)park\.(?:com|net|org|me|io|to)|parkmanga\.(?:com|net|org)|mpark\.to)'

// site is what the classes have in common.
const site = Class{
	category: 'mangapark'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangaparkChapterExtractor'
		category: 'mangapark'
		pattern:  base_pattern + r'/(?:title/[^/?#]+/|comic/\d+/[^/?#]+/[^/?#]+-i)(\d+)'
		example:  'https://mangapark.net/title/MANGA/12345-en-ch.01'
		new:      fn () Site {
			return &MangaparkChapter{}
		}
	},
	Class{
		...site
		name:        'MangaparkMangaExtractor'
		subcategory: 'manga'
		pattern:     base_pattern + r'/(?:title|comic)/(\d+)(?:[/-][^/?#]*)?/?$'
		example:     'https://mangapark.net/title/12345-MANGA'
		new:         fn () Site {
			return &MangaparkManga{}
		}
	},
]

// parse_chapter_title gives the volume, chapter, minor part, and title.
fn parse_chapter_title(title Value) !(string, string, string, string) {
	if !title.is_str() {
		return value.new_error('TypeError',
			"expected string or bytes-like object, got '${title.type_name()}'")
	}
	m := re.re(r'(?i)(?:vol(?:\.|ume)?\s*(\d+)\s*)?ch(?:\.|apter)?\s*(\d+)([^\s:]*)(?:\s*:\s*(.*))?').match_(title.s) or {
		return '', '', '', ''
	}
	return m.group(1), m.group(2), m.group(3), m.group(4)
}

// parse_date is self.parse_timestamp(ms / 1000).
fn parse_date(ms Value) !DateTime {
	if !ms.is_number() {
		return value.new_error('TypeError',
			"unsupported operand type(s) for /: '${ms.type_name()}' and 'int'")
	}
	return dt.parse_ts(ms.f64() / 1000)
}

// language_of is util.code_to_language(), with None for an unknown code.
fn language_of(code string) Value {
	name := util.code_to_language(code)
	return if name == '' { value.none_ } else { v(name) }
}

fn extract_manga(mut x extractor.Extractor, manga_id Value) !Value {
	return request_graphql(mut x, 'Get_comicNode', value.dict({
		'getComicNodeId': manga_id
	}))!.at('data')!
}

fn extract_chapter(mut x extractor.Extractor, chapter_id string) !Value {
	return request_graphql(mut x, 'Get_chapterNode', value.dict({
		'getChapterNodeId': v(chapter_id)
	}))!.at('data')!
}

fn extract_chapters_all(mut x extractor.Extractor, manga_id string) !Value {
	return request_graphql(mut x, 'Get_comicChapterList', value.dict({
		'comicId': v(manga_id)
	}))!
}

fn extract_chapters_source(mut x extractor.Extractor, source_id Value) !Value {
	return request_graphql(mut x, 'get_content_source_chapterList', value.dict({
		'sourceId': source_id
	}))!
}

fn request_graphql(mut x extractor.Extractor, opname string, variables Value) !Value {
	url := x.root + '/apo/'
	data := value.dict({
		'query':         v(graphql[opname])
		'variables':     variables
		'operationName': v(opname)
	})
	res := x.request_json(url, method: 'POST', json: data)!.at('data')!
	if !res.is_dict() {
		return value.new_error('AttributeError',
			"'${res.type_name()}' object has no attribute 'popitem'")
	}
	values := res.values()
	if values.len == 0 {
		return value.new_error('KeyError', 'popitem(): dictionary is empty')
	}
	return values.last()
}

struct MangaparkChapter {
	extractor.GalleryExtractor
mut:
	urls Value
}

fn (mut x MangaparkChapter) setup() ! {
	x.root = text.root_from_url(x.url)
}

fn (mut x MangaparkChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x MangaparkChapter) metadata(page string) !Value {
	mut base := x.base()
	chapter := extract_chapter(mut base, x.group(0))!
	manga_id := chapter.at('comicNode', 'id')!
	manga := x.cache('mangapark._extract_manga-${manga_id}', fn [mut base, manga_id] () !Value {
		return extract_manga(mut base, manga_id)!
	})!

	x.urls = chapter.at('imageFile', 'urlList')!
	vol, ch, minor, title := parse_chapter_title(chapter.at('dname')!)!
	lang := chapter.get('lang').or_(v('en'))

	return value.dict({
		'manga':         manga.at('name')!
		'manga_id':      v(text.parse_int(manga.at('id')!))
		'artist':        manga.at('artists')!
		'author':        manga.at('authors')!
		'genre':         manga.at('genres')!
		'volume':        v(text.parse_int(vol))
		'chapter':       v(text.parse_int(ch))
		'chapter_minor': v(minor)
		'chapter_id':    v(text.parse_int(chapter.at('id')!))
		'title':         v(title)
		'lang':          lang
		'language':      language_of(lang.str())
		'source':        chapter.at('srcTitle')!
		'source_id':     chapter.at('sourceId')!
		'date':          v(parse_date(chapter.at('dateCreate')!)!)
	})
}

fn (mut x MangaparkChapter) images(page string, emit Emit) ! {
	for url in x.urls.iter()! {
		emit(extractor.image(url.str()))!
	}
}

struct MangaparkManga {
	extractor.Extractor
mut:
	manga_id i64
}

fn (mut x MangaparkManga) setup() ! {
	x.root = text.root_from_url(x.url)
	x.manga_id = text.parse_int(x.group(0))
}

fn (mut x MangaparkManga) items() ! {
	for item in x.chapters()!.iter()! {
		chapter := item.at('data')!
		url := x.root + chapter.at('urlPath')!.str()

		vol, ch, minor, title := parse_chapter_title(chapter.at('dname')!)!
		lang := chapter.get('lang').or_(v('en'))

		data := value.dict({
			'manga_id':      v(x.manga_id)
			'volume':        v(text.parse_int(vol))
			'chapter':       v(text.parse_int(ch))
			'chapter_minor': v(minor)
			'chapter_id':    chapter.at('id')!
			'title':         chapter.at('title')!.or_(v(title))
			'lang':          lang
			'language':      language_of(lang.str())
			'source':        chapter.at('srcTitle')!
			'source_id':     chapter.at('sourceId')!
			'date':          v(parse_date(chapter.at('dateCreate')!)!)
			'_extractor':    v('MangaparkChapterExtractor')
		})
		x.yield_queue(url, data)!
	}
}

fn (mut x MangaparkManga) chapters() !Value {
	mut base := x.base()
	source := x.config('source')
	chapters := if source.truthy() {
		source_id := x.select_source(source)!
		x.log.debug('Requesting chapters for source_id ${source_id}')
		extract_chapters_source(mut base, source_id)!
	} else {
		extract_chapters_all(mut base, x.group(0))!
	}

	if x.config('chapter-reverse').truthy() {
		chapters.reverse()
	}
	return chapters
}

fn (mut x MangaparkManga) select_source(source Value) !Value {
	if source.is_int() {
		return source
	}

	mut group, _, lang := text.partition(source.str(), ':')
	group = text.lower(group)

	variables := value.dict({
		'comicId':     v(x.manga_id)
		'dbStatuss':   v(['normal'])
		'haveChapter': v(true)
	})
	mut base := x.base()
	for item in request_graphql(mut base, 'get_content_comic_sources', variables)!.iter()! {
		data := item.at('data')!
		if (group == '' || text.lower(data.at('srcTitle')!.str()) == group)
			&& (lang == '' || data.at('lang')! == v(lang)) {
			return data.at('id')!
		}
	}

	return exception.abort("'${source}' does not match any available source")
}
