// Copyright 2020 Jake Mannens
// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.mangakakalot.gg/ and mirror sites
module manganelo

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const family = extractor.new_family('manganelo', [
	Instance{
		category: 'nelomanga'
		root:     'https://www.nelomanga.net'
		pattern:  r'(?:www\.)?nelomanga\.net'
	},
	Instance{
		category: 'natomanga'
		root:     'https://www.natomanga.com'
		pattern:  r'(?:www\.)?natomanga\.com'
	},
	Instance{
		category: 'manganato'
		root:     'https://www.manganato.gg'
		pattern:  r'(?:www\.)?manganato\.gg'
	},
	Instance{
		category: 'mangakakalot'
		root:     'https://www.mangakakalot.gg'
		pattern:  r'(?:www\.)?mangakakalot\.gg'
	},
])

// site is what the classes have in common.
const site = Class{
	request_interval: '0.5-1.5'
	basecategory:     'manganelo'
	family:           family
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:             'ManganeloChapterExtractor'
		request_interval: '0.5-1.5'
		basecategory:     'manganelo'
		family:           family
		pattern:          '(/manga/[^/?#]+/chapter-[^/?#]+)'
		example:          'https://www.mangakakalot.gg/manga/MANGA_NAME/chapter-123'
		new:              fn () Site {
			return &ManganeloChapter{}
		}
	},
	Class{
		...extractor.manga_class
		name:             'ManganeloMangaExtractor'
		request_interval: '0.5-1.5'
		basecategory:     'manganelo'
		chapterclass:     'ManganeloChapterExtractor'
		family:           family
		pattern:          '(/manga/[^/?#]+)\$'
		example:          'https://www.mangakakalot.gg/manga/MANGA_NAME'
		new:              fn () Site {
			return &ManganeloManga{}
		}
	},
	Class{
		...site
		name:        'ManganeloGenreExtractor'
		subcategory: 'genre'
		pattern:     '/genre/([^/?#]+)'
		example:     'https://www.mangakakalot.gg/genre/GENRE'
		new:         fn () Site {
			return &ManganeloGenre{}
		}
	},
	Class{
		...site
		name:        'ManganeloBookmarkExtractor'
		subcategory: 'bookmark'
		pattern:     '/bookmark'
		example:     'https://www.mangakakalot.gg/bookmark'
		new:         fn () Site {
			return &ManganeloBookmark{}
		}
	},
]

struct ManganeloChapter {
	extractor.GalleryExtractor
}

fn (mut x ManganeloChapter) setup() ! {
	x.page_url = x.root + x.group(-1)
}

fn (mut x ManganeloChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x ManganeloChapter) metadata(page string) !Value {
	mut extr := text.extract_from(page)

	data := value.dict({
		'date':         v(dt.parse_iso(value.slice(extr.get('"datePublished": "', '"'), 0, 19)))
		'date_updated': v(dt.parse_iso(value.slice(extr.get('"dateModified": "', '"'), 0, 19)))
		'manga_id':     v(text.parse_int(extr.get('comic_id =', ';')))
		'chapter_id':   v(text.parse_int(extr.get('chapter_id =', ';')))
		'manga':        v(extr.get('comic_name =', ';').trim('" '))
		'lang':         v('en')
		'language':     v('English')
	})

	chapter_name := extr.get('chapter_name =', ';').trim('" ')
	_, _, number := text.rpartition(chapter_name, ' ')
	chapter, sep, minor := text.partition(number, '.')
	data.set('chapter', text.parse_int(chapter))
	data.set('chapter_minor', sep + minor)
	data.set('author', text.strip(extr.get('. Author:', ' already has ')))

	return data
}

fn (mut x ManganeloChapter) images(page string, emit Emit) ! {
	mut extr := text.extract_from(page)
	mut cdns := util.json_loads(extr.get('var cdns =', ';'))!.idx(0)!
	imgs := util.json_loads(extr.get('var chapterImages =', ';'))!

	if cdns.idx(-1)!.str() != '/' {
		cdns = v(cdns.str() + '/')
	}

	for path in imgs.iter()! {
		emit(extractor.image(cdns.str() + path.str()))!
	}
}

struct ManganeloManga {
	extractor.MangaExtractor
}

fn (mut x ManganeloManga) setup() ! {
	// upstream does not call MangaExtractor.__init__() here: there is no 'chapter-reverse'
	x.page_url = x.root + x.group(-1)
}

fn (mut x ManganeloManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x ManganeloManga) chapters(page string) ![]Value {
	mut extr := text.extract_from(page)

	manga_url := extr.get('property="og:url" content="', '"')
	_, _, manga_slug := text.rpartition(manga_url, '/')

	info := value.dict({
		'manga':        v(text.unescape(extr.get('<h1>', '<')))
		'manga_url':    v(manga_url)
		'manga_slug':   v(manga_slug)
		'author':       v(text.remove_html(extr.get('<li>Author(s) :', '</li>')))
		'status':       v(text.strip(extr.get('<li>Status :', '<')))
		'date_updated': v(dt.parse(text.strip(extr.get('<li>Last updated :', '<')),
			'%b-%d-%Y %I:%M:%S %p'))
	})
	mut tags := []string{}
	for i, tag in text.split_html(extr.get('>Genres :', '</li>')) {
		if i % 2 == 0 {
			tags << tag
		}
	}
	tags.sort()
	info.set('tags', tags)
	info.set('lang', 'en')

	base := manga_url + '/'
	url := '${x.root}/api/manga/${manga_slug}/chapters?limit=-1'

	mut results := []Value{}
	data := x.request_json(url)!.at('data')!
	for ch in data.at('chapters')!.iter()! {
		slug := ch.at('chapter_slug')!.str()
		chapter, sep, minor := text.partition(value.slice(slug, 8), '-')
		results << extractor.chapter(base + slug, info.merge(value.dict({
			'chapter':       v(text.parse_int(chapter))
			'chapter_minor': v((if sep != '' { '.' } else { '' }) + minor)
			'date':          v(dt.parse_iso(ch.at('updated_at')!))
			'views':         ch.at('view')!
		})))
	}
	return results
}

struct ManganeloGenre {
	extractor.Extractor
}

fn (mut x ManganeloGenre) items() ! {
	data := value.dict({
		'_extractor': v('ManganeloMangaExtractor')
	})

	url := '${x.root}/genre/${x.group(-1)}'
	params := value.dict({
		'page': v(1)
	})

	mut page := x.request(url, params: params)!.text()
	last := text.parse_int(text.extr(page, '>Last(', ')'))

	for {
		for manga in text.extract_iter(page, 'class="list-comic-item-wrap', '</a>') {
			x.yield_queue(text.extr(manga, ' href="', '"'), data)!
		}

		num := params.at('page')!.int()
		if num >= last {
			break
		}
		params.set('page', num + 1)
		page = x.request(url, params: params)!.text()
	}
}

struct ManganeloBookmark {
	extractor.Extractor
}

fn (mut x ManganeloBookmark) items() ! {
	data := value.dict({
		'_extractor': v('ManganeloMangaExtractor')
	})

	url := x.root + '/bookmark'
	params := value.dict({
		'page': v(1)
	})

	response := x.request(url, params: params)!
	if response.history.len > 0 {
		return exception.auth_required(['authenticated cookies'], resource: 'your bookmarks')
	}
	mut page := response.text()
	last := text.parse_int(text.extr(page, '>Last(', ')'))

	for {
		for bookmark in text.extract_iter(page, 'class="user-bookmark-item ', '</a>') {
			x.yield_queue(text.extr(bookmark, ' href="', '"'), data)!
		}

		num := params.at('page')!.int()
		if num >= last {
			break
		}
		params.set('page', num + 1)
		page = x.request(url, params: params)!.text()
	}
}
