// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangareader.to/
module mangareader

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?mangareader\.to'

// site is what the classes have in common.
const site = Class{
	category: 'mangareader'
	root:     'https://mangareader.to'
}

pub const classes = [
	Class{
		...site
		name:          'MangareaderChapterExtractor'
		subcategory:   'chapter'
		directory_fmt: ['{category}', '{manga}',
			'{volume:?v/ />02}{chapter:?c//>03}{chapter_minor:?//}{title:?: //}']
		filename_fmt:  '{manga}{volume:?_v//>02}{chapter:?_c//>03}{chapter_minor:?//}_{page:>03}.{extension}'
		archive_fmt:   '{manga_id}_{chapter_id}_{page}'
		enum_key:      'page'
		pattern:       base_pattern + r'/read/([\w-]+-\d+)/([^/?#]+)/(chapter|volume)-(\d+[^/?#]*)'
		example:       'https://mangareader.to/read/MANGA-123/LANG/chapter-123'
		new:           fn () Site {
			return &MangareaderChapter{}
		}
	},
	Class{
		...site
		name:             'MangareaderMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangareaderChapterExtractor'
		pattern:          base_pattern + r'/([\w-]+-\d+)'
		example:          'https://mangareader.to/MANGA-123'
		new:              fn () Site {
			return &MangareaderManga{}
		}
	},
]

fn manga_info(mut x extractor.Extractor, manga_path string) !Value {
	return x.cache('mangareader._manga_info-${manga_path}', fn [mut x, manga_path] () !Value {
		return extract_manga(mut x, manga_path)!
	})!
}

fn extract_manga(mut x extractor.Extractor, manga_path string) !Value {
	html := x.request('${x.root}/${manga_path}')!.text()

	_, _, mid := text.rpartition(manga_path, '-')
	mut extr := text.extract_from(html)
	url := extr.get('property="og:url" content="', '"')
	_, _, name := text.rpartition(url, '/')
	slug, _, _ := text.rpartition(name, '-')
	manga := value.dict({
		'manga_url':  v(url)
		'manga_slug': v(slug)
		'manga_id':   v(text.parse_int(mid))
		'manga':      v(text.unescape(extr.get('class="manga-name">', '<')))
		'manga_alt':  v(text.unescape(extr.get('class="manga-name-or">', '<')))
		'tags':       v(text.split_html(extr.get('class="genres">', '</div>')))
		'type':       v(text.remove_html(extr.get('>Type:', '</div>')))
		'status':     v(text.remove_html(extr.get('>Status:', '</div>')))
	})
	mut author := []string{}
	for i, part in text.split_html(extr.get('>Authors:', '</div>')) {
		if i % 2 == 0 {
			author << part
		}
	}
	manga.set('author', author)
	manga.set('published', text.remove_html(extr.get('>Published:', '</div>')))
	manga.set('score', text.parse_float(text.remove_html(extr.get('>Score:', '</div>'))))
	manga.set('views',
		text.parse_int(text.remove_html(extr.get('>Views:', '</div>')).replace(',', '')))

	base := x.root

	// extract all chapters
	chapters := new_dict()
	manga.set('_chapters', chapters)
	for group in text.extract_iter(extr.get('class="chapters-list-ul">', '    </div>'), '<ul', '</ul>') {
		lang := text.extr(group, ' id="', '-chapters"')

		current := new_dict()
		chapters.set(lang, current)
		for ch in text.extract_iter(group, '<li ', '</li>') {
			path := text.extr(ch, 'href="', '"')
			chap := text.extr(ch, 'data-number="', '"')
			_, _, title := text.partition(text.unescape(text.extr(ch, 'class="name">', '<')),
				':')

			chapter, sep, minor := text.partition(chap, '.')
			current.set(chap, value.dict({
				'title':          v(text.strip(title))
				'chapter':        v(text.parse_int(chapter))
				'chapter_minor':  v(sep + minor)
				'chapter_string': v(chap)
				'chapter_url':    v(base + path)
				'lang':           v(lang.all_before('-'))
			}))
		}
	}

	// extract all volumes
	volumes := new_dict()
	manga.set('_volumes', volumes)
	groups := extr.get('class="volume-list-ul">', '</section>').split('<div class="manga_list-wrap')
	for group in groups#[1..] {
		lang := text.extr(group, ' id="', '-volumes"')

		current := new_dict()
		volumes.set(lang, current)
		for vol in text.extract_iter(group, 'class="item">', '</div>') {
			path := text.extr(vol, 'href="', '"')
			_, _, voln := text.rpartition(text.extr(vol, 'tick-vol">', '<'), ' ')

			current.set(voln, value.dict({
				'volume':         v(text.parse_int(voln))
				'volume_cover':   v(text.extr(vol, ' src="', '"'))
				'chapter':        v(0)
				'chapter_minor':  v('')
				'chapter_string': v(voln)
				'chapter_url':    v(base + path)
				'lang':           v(lang.all_before('-'))
			}))
		}
	}

	// extract remaining metadata
	manga.set('description',
		text.strip(text.unescape(extr.get('class="description-modal">', '</div>'))))

	return manga
}

struct MangareaderChapter {
	extractor.GalleryExtractor
mut:
	cid string
}

fn (mut x MangareaderChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x MangareaderChapter) metadata(_ string) !Value {
	path, lang, typ, chstr := x.group(0), x.group(1), x.group(2), x.group(3)

	settings := util.json_dumps(value.dict({
		'readingMode':      v('vertical')
		'readingDirection': v('rtl')
		'quality':          v('high')
	}))
	x.cookies.set('mr_settings', settings, 'mangareader.to')

	url := '${x.root}/read/${path}/${lang}/${typ}-${chstr}'
	page := x.request(url)!.text()
	x.cid = text.extr(page, 'data-reading-id="', '"')

	mut base := x.base()
	manga := manga_info(mut base, path)!
	data := manga.merge(manga.at('_${typ}s', lang, chstr)!)
	data.set('chapter_id', text.parse_int(x.cid))
	return data
}

fn (mut x MangareaderChapter) images(page string, emit Emit) ! {
	key := if x.group(2) == 'chapter' { 'chap' } else { 'vol' }
	url := '${x.root}/ajax/image/list/${key}/${x.cid}'
	params := value.dict({
		'mode':        v('vertical,')
		'quality':     v('high,')
		'hozPageSize': v('1,')
	})
	headers := {
		'X-Requested-With': 'XMLHttpRequest'
		'Sec-Fetch-Dest':   'empty'
		'Sec-Fetch-Mode':   'cors'
		'Sec-Fetch-Site':   'same-origin'
	}
	html := x.request_json(url, params: params, headers: headers)!.at('html')!

	for src in text.extract_iter(html.s, 'data-url="', '"') {
		emit(extractor.image(src))!
	}
}

struct MangareaderManga {
	extractor.MangaExtractor
}

fn (mut x MangareaderManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x MangareaderManga) chapters(page string) ![]Value {
	mut base := x.base()
	manga := manga_info(mut base, x.group(0))!
	lang := x.config('lang').or_(v('en')).str()

	mut results := []Value{}
	for info in manga.at('_chapters', lang)!.values() {
		results << extractor.chapter(info.at('chapter_url')!.str(), manga.merge(info))
	}
	return results
}
