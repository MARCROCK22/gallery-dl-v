// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangafire.to/
module mangafire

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
		pattern:       base_pattern + r'/read/([\w-]+\.(\w+))/([\w-]+)/((chapter|volume)-\d+(?:\D.*)?)'
		example:       'https://mangafire.to/read/MANGA.ID/LANG/chapter-123'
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
		pattern:          base_pattern + r'/manga/([\w-]+)\.(\w+)'
		example:          'https://mangafire.to/manga/MANGA.ID'
		new:              fn () Site {
			return &MangafireManga{}
		}
	},
]

fn manga_info(mut x extractor.Extractor, manga_path string) !Value {
	return x.cache('mangafire._manga_info-${manga_path}', fn [mut x, manga_path] () !Value {
		url := '${x.root}/manga/${manga_path}'
		page := x.request(url)!.text()
		slug, _, mid := text.rpartition(manga_path, '.')

		mut extr := text.extract_from(page)
		manga := value.new_dict()
		manga.set('cover', text.extr(extr.get('class="poster">', '</div>'), 'src="', '"'))
		manga.set('status', text.title(extr.get('<p>', '<').replace('_', ' ')))
		manga.set('manga', text.unescape(extr.get('itemprop="name">', '<')))
		manga.set('manga_id', mid)
		manga.set('manga_slug', slug)
		manga.set('manga_titles', text.unescape(extr.get('<h6>', '<')).split('; '))
		manga.set('type', text.remove_html(extr.get('class="min-info">', '</a>')))
		manga.set('author', names(extr.get('<span>Author:</span>', '</div>')))
		manga.set('published', text.remove_html(extr.get('<span>Published:</span>', '</div>')))
		mut tags := []string{}
		for i, tag in text.split_html(extr.get('<span>Genres:</span>', '</div>')) {
			if i % 2 == 0 {
				tags << tag
			}
		}
		manga.set('tags', tags)
		manga.set('publisher', names(extr.get('<span>Mangazines:</span>', '</div>')))
		manga.set('score', text.parse_float(text.remove_html(extr.get('class="score">', ' / '))))
		manga.set('description', text.remove_html(extr.get('id="synopsis">', '<script>')))
		return manga
	})!
}

// names are those of a list of links; none when there is only an empty one.
fn names(html string) []string {
	lst := text.unescape(text.remove_html(html)).split(' , ')
	return if lst.len == 1 && lst[0] == '' { []string{} } else { lst }
}

fn manga_chapters(mut x extractor.Extractor, manga_id string, typ string, lang string) !Value {
	key := "mangafire._manga_chapters-('${manga_id}', '${typ}', '${lang}')"
	return x.cache(key, fn [mut x, manga_id, typ, lang] () !Value {
		url := '${x.root}/ajax/read/${manga_id}/${typ}/${lang}'
		params := value.dict({
			'vrf': v(generate_vrf('${manga_id}@${typ}@${lang}'))
		})
		headers := {
			'x-requested-with': 'XMLHttpRequest'
		}
		data := x.request_json(url, params: params, headers: headers)!

		needle := '${manga_id}/${lang}/'
		chapters := value.new_dict()
		for anchor in text.extract_iter(data.at('result', 'html')!.s, '<a ', '>') {
			chapters.set(text.extr(anchor, needle, '"'), anchor)
		}
		return chapters
	})!
}

fn chapter_info(mut x extractor.Extractor, info string) !Value {
	return x.cache('mangafire._chapter_info-${info}', fn [info] () !Value {
		parts := text.rsplit(text.extr(info, 'href="', '"'), '/', 2)
		if parts.len != 3 {
			return value.new_error('ValueError',
				'not enough values to unpack (expected 3, got ${parts.len})')
		}
		lang, chapter_string := parts[1], parts[2]

		if chapter_string.starts_with('vol') {
			volume := text.extr(info, 'data-number="', '"')
			volume_id := text.parse_int(text.extr(info, 'data-id="', '"'))
			return value.dict({
				'volume':         v(text.parse_int(volume))
				'volume_id':      v(volume_id)
				'chapter':        v(0)
				'chapter_minor':  v('')
				'chapter_string': v(chapter_string)
				'chapter_id':     v(volume_id)
				'title':          v(text.unescape(text.extr(info, 'title="', '"')))
				'lang':           v(lang)
			})
		}

		chapter, sep, minor := text.partition(text.extr(info, 'data-number="', '"'), '.')
		return value.dict({
			'chapter':        v(text.parse_int(chapter))
			'chapter_minor':  v(sep + minor)
			'chapter_string': v(chapter_string)
			'chapter_id':     v(text.parse_int(text.extr(info, 'data-id="', '"')))
			'title':          v(text.unescape(text.extr(info, 'title="', '"')))
			'lang':           v(lang)
		})
	})!
}

struct MangafireChapter {
	extractor.GalleryExtractor
mut:
	typ        string
	chapter_id string
}

fn (mut x MangafireChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x MangafireChapter) metadata(page string) !Value {
	manga_path, manga_id, lang := x.group(0), x.group(1), x.group(2)
	x.typ = x.group(4)

	mut base := x.base()
	anchor := chapter_anchor(mut base, manga_id, x.typ, lang, x.group(3)) or {
		if exception.name(err) == 'KeyError' {
			return exception.not_found('chapter')
		}
		return err
	}
	x.chapter_id = text.extr(anchor, 'data-id="', '"')

	return manga_info(mut base, manga_path)!.merge(chapter_info(mut base, anchor)!)
}

fn chapter_anchor(mut x extractor.Extractor, manga_id string, typ string, lang string, info string) !string {
	return manga_chapters(mut x, manga_id, typ, lang)!.at(info)!.str()
}

fn (mut x MangafireChapter) images(page string, emit Emit) ! {
	url := '${x.root}/ajax/read/${x.typ}/${x.chapter_id}'
	params := value.dict({
		'vrf': v(generate_vrf('${x.typ}@${x.chapter_id}'))
	})
	headers := {
		'x-requested-with': 'XMLHttpRequest'
	}
	data := x.request_json(url, params: params, headers: headers)!

	for image in data.at('result', 'images')!.iter()! {
		emit(extractor.image(image.idx(0)!.str()))!
	}
}

struct MangafireManga {
	extractor.MangaExtractor
}

fn (mut x MangafireManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x MangafireManga) chapters(page string) ![]Value {
	manga_slug, manga_id := x.group(0), x.group(1)
	lang := x.config('lang').or_(v('en')).str()

	mut base := x.base()
	manga := manga_info(mut base, '${manga_slug}.${manga_id}')!
	chapters := manga_chapters(mut base, manga_id, 'chapter', lang)!

	mut results := []Value{}
	for anchor in chapters.values() {
		results << extractor.chapter(x.root + text.extr(anchor.str(), 'href="', '"'),
			manga.merge(chapter_info(mut base, anchor.str())!))
	}
	return results
}
