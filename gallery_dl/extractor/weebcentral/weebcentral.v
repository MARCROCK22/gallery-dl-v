// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://weebcentral.com/
module weebcentral

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?weebcentral\.com'

// site is what the classes have in common.
const site = Class{
	category:         'weebcentral'
	root:             'https://weebcentral.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:             'WeebcentralChapterExtractor'
		category:         'weebcentral'
		root:             'https://weebcentral.com'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'(/chapters/(\w+))'
		example:          'https://weebcentral.com/chapters/01JHABCDEFGHIJKLMNOPQRSTUV'
		new:              fn () Site {
			return &WeebcentralChapter{}
		}
	},
	Class{
		...site
		name:             'WeebcentralMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'WeebcentralChapterExtractor'
		pattern:          base_pattern + r'/series/(\w+)'
		example:          'https://weebcentral.com/series/01J7ABCDEFGHIJKLMNOPQRSTUV/TITLE'
		new:              fn () Site {
			return &WeebcentralManga{}
		}
	},
]

fn manga_info(mut x extractor.Extractor, manga_id string) !Value {
	return x.cache('weebcentral._manga_info-${manga_id}', fn [mut x, manga_id] () !Value {
		return extract_manga(mut x, manga_id)!
	})!
}

fn extract_manga(mut x extractor.Extractor, manga_id string) !Value {
	page := x.request('${x.root}/series/${manga_id}')!.text()
	mut extr := text.extract_from(page)

	return value.dict({
		'manga_id':    v(manga_id)
		'lang':        v('en')
		'language':    v('English')
		'manga':       v(text.unescape(extr.get('<title>', ' | Weeb Central')))
		'author':      v(odd(text.split_html(extr.get('<strong>Author', '</li>'))))
		'tags':        v(odd(text.split_html(extr.get('<strong>Tag', '</li>'))))
		'type':        v(text.remove_html(extr.get('<strong>Type: ', '</li>')))
		'status':      v(text.remove_html(extr.get('<strong>Status: ', '</li>')))
		'release':     v(text.remove_html(extr.get('<strong>Released: ', '</li>')))
		'official':    v(extr.get('<strong>Official Translatio', '</li>').contains('>Yes'))
		'description': v(text.unescape(text.remove_html(extr.get('<strong>Description', '</li>'))))
	})
}

// odd is a[1::2].
fn odd(a []string) []string {
	mut res := []string{}
	for i, s in a {
		if i % 2 == 1 {
			res << s
		}
	}
	return res
}

struct WeebcentralChapter {
	extractor.GalleryExtractor
}

fn (mut x WeebcentralChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x WeebcentralChapter) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	manga_id := extr.get("'series_id': '", "'")
	chapter_type := extr.get("'chapter_type': '", "'")
	chapter, sep, minor := text.partition(extr.get("'number': '", "'"), '.')

	mut base := x.base()
	return manga_info(mut base, manga_id)!.merge(value.dict({
		'chapter':       v(text.parse_int(chapter))
		'chapter_id':    v(x.group(1))
		'chapter_type':  v(chapter_type)
		'chapter_minor': v(sep + minor)
	}))
}

fn (mut x WeebcentralChapter) images(_ string, emit Emit) ! {
	referer := x.page_url
	url := referer + '/images'
	params := value.dict({
		'is_prev':       v('False')
		'current_page':  v('1')
		'reading_style': v('long_strip')
	})
	headers := {
		'Accept':         '*/*'
		'Referer':        referer
		'HX-Request':     'true'
		'HX-Current-URL': referer
	}
	page := x.request(url, params: params, headers: headers)!.text()
	mut extr := text.extract_from(page)

	for {
		src := extr.get('src="', '"')
		if src == '' {
			break
		}
		emit(extractor.image(src, value.dict({
			'width':  v(text.parse_int(extr.get('width="', '"')))
			'height': v(text.parse_int(extr.get('height="', '"')))
		})))!
	}
}

struct WeebcentralManga {
	extractor.MangaExtractor
}

fn (mut x WeebcentralManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x WeebcentralManga) chapters(_ string) ![]Value {
	manga_id := x.group(0)
	referer := '${x.root}/series/${manga_id}'
	url := referer + '/full-chapter-list'
	headers := {
		'Accept':         '*/*'
		'Referer':        referer
		'HX-Request':     'true'
		'HX-Target':      'chapter-list'
		'HX-Current-URL': referer
	}
	page := x.request(url, headers: headers)!.text()
	mut extr := text.extract_from(page)
	mut base := x.base()
	data := manga_info(mut base, manga_id)!
	base_url := x.root + '/chapters/'

	mut results := []Value{}
	for {
		chapter_id := extr.get('/chapters/', '"')
		if chapter_id == '' {
			break
		}
		typ, _, chapter_string := text.partition(extr.get('<span class="">', '<'), ' ')
		chapter, sep, minor := text.partition(chapter_string, '.')

		results << extractor.chapter(base_url + chapter_id, value.dict({
			'chapter_id':    v(chapter_id)
			'chapter':       v(text.parse_int(chapter))
			'chapter_minor': v(sep + minor)
			'chapter_type':  v(typ)
			'date':          v(dt.parse_iso(value.slice(extr.get(' datetime="', '"'), 0, -5)))
		}).merge(data))
	}
	return results
}
