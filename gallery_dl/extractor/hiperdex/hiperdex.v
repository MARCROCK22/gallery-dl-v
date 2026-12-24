// Copyright 2020-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hiperdex.com/
module hiperdex

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'((?:https?://)?(?:www\.)?(?:1st)?hiper(?:dex|toon)\d?\.(?:com|net|info|top))'

// site is what the classes have in common.
const site = Class{
	category: 'hiperdex'
	root:     'https://hiperdex.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'HiperdexChapterExtractor'
		category: 'hiperdex'
		root:     'https://hiperdex.com'
		pattern:  base_pattern + '(/mangas?/([^/?#]+)/([^/?#]+))'
		example:  'https://hiperdex.com/manga/MANGA/CHAPTER/'
		new:      fn () Site {
			return &HiperdexChapter{}
		}
	},
	Class{
		...site
		name:             'HiperdexMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'HiperdexChapterExtractor'
		pattern:          base_pattern + '(/mangas?/([^/?#]+))/?\$'
		example:          'https://hiperdex.com/manga/MANGA/'
		new:              fn () Site {
			return &HiperdexManga{}
		}
	},
	Class{
		...site
		name:         'HiperdexArtistExtractor'
		subcategory:  'artist'
		chapterclass: 'HiperdexMangaExtractor'
		reverse:      false
		pattern:      base_pattern + '(/manga-a(?:rtist|uthor)/(?:[^/?#]+))'
		example:      'https://hiperdex.com/manga-artist/NAME/'
		new:          fn () Site {
			return &HiperdexArtist{}
		}
	},
]

fn cached_manga_data(mut x extractor.Extractor, slug string) !Value {
	return x.cache('hiperdex.manga_data-${slug}', fn [mut x, slug] () !Value {
		return manga_data(mut x, slug)!
	})!
}

fn manga_data(mut x extractor.Extractor, slug string) !Value {
	manga := request_api(mut x, 'series.bySlugWithGenres', v({
		'slug': slug
	}))!
	if manga.is_none() {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'pop'")
	}
	manga.set('manga', manga.pop('title'))
	manga.set('manga_id', manga.pop('id'))
	manga.set('manga_slug', manga.pop('slug'))
	manga.set('manga_cover', manga.pop('coverUrl'))
	manga.set('description', manga.pop('synopsis'))
	manga.set('author', manga.pop('authors'))
	manga.set('artist', manga.pop('artists'))
	manga.set('tags', manga.pop('genres'))
	manga.set('manga_date', dt.parse_iso(manga.pop('createdAt')))
	manga.set('manga_date_updated', dt.parse_iso(manga.pop('updatedAt')))

	return manga
}

fn chapter_data(mut x extractor.Extractor, manga string, chapter_string string) !Value {
	chapter, _, minor := text.partition(chapter_string.trim_string_left('chapter-'), '-')
	return cached_manga_data(mut x, text.lower(manga))!.merge(value.dict({
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(if minor != '' && minor != 'end' { '.' + minor } else { '' })
	}))
}

fn request_api(mut x extractor.Extractor, endpoint string, params Value) !Value {
	url := 'https://hiperdex.com/api/trpc/' + endpoint
	input := util.json_dumps(value.dict({
		'json': params
	}))
	headers := {
		'x-cfg-auth': 'yceqt7qgu004'
	}

	result := x.request_json(url,
		params:  v({
			'input': input
		})
		headers: headers
	)!
	return result.at('result', 'data', 'json')!
}

struct HiperdexChapter {
	extractor.GalleryExtractor
mut:
	manga   string
	chapter string
}

fn (mut x HiperdexChapter) setup() ! {
	x.manga, x.chapter = x.group(2), x.group(3)
	x.root = text.ensure_http_scheme(x.group(0))
	x.page_url = x.root + x.group(1)
}

fn (mut x HiperdexChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x HiperdexChapter) metadata(_ string) !Value {
	mut base := x.base()
	return chapter_data(mut base, x.manga, x.chapter)!
}

fn (mut x HiperdexChapter) images(_ string, emit Emit) ! {
	mut base := x.base()
	pages := request_api(mut base, 'reader.chapterPages', value.dict({
		'seriesSlug':    v(x.manga)
		'chapterNumber': v(v(x.chapter).to_f64()!)
	}))!
	for page in sorted_pages(pages.iter()!)! {
		emit(extractor.image(page.at('webpUrl')!.str(), page))!
	}
}

// sorted_pages is `pages.sort(key=lambda x: x.get("pageOrder"))`.
fn sorted_pages(pages []Value) ![]Value {
	mut res := []Value{cap: pages.len}
	for page in pages {
		mut i := res.len
		for i > 0 && page.get('pageOrder').compare(res[i - 1].get('pageOrder'))! < 0 {
			i--
		}
		res.insert(i, page)
	}
	return res
}

struct HiperdexManga {
	extractor.MangaExtractor
mut:
	manga string
}

fn (mut x HiperdexManga) setup() ! {
	x.manga = x.group(2)
	x.root = text.ensure_http_scheme(x.group(0))
	x.MangaExtractor.setup()!
	x.page_url = x.root + x.group(1)
}

fn (mut x HiperdexManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x HiperdexManga) chapters(page string) ![]Value {
	mut base := x.base()
	manga := cached_manga_data(mut base, x.manga)!
	manga_url := '${x.root}/manga/${manga.at('manga_slug')!}/'
	chapters := request_api(mut base, 'series.chapters', value.dict({
		'seriesId': manga.at('manga_id')!
	}))!

	mut results := []Value{}
	for ch in chapters.iter()! {
		number := ch.at('number')!.str()
		data := value.dict({
			'date':         v(dt.parse_iso(ch.pop('createdAt')))
			'date_updated': v(dt.parse_iso(ch.pop('updatedAt')))
		})
		data.update(chapter_data(mut base, x.manga, number)!)
		data.update(ch)
		results << extractor.chapter(manga_url + number, data)
	}
	return results
}

struct HiperdexArtist {
	extractor.MangaExtractor
}

fn (mut x HiperdexArtist) setup() ! {
	x.root = text.ensure_http_scheme(x.group(0))
	x.MangaExtractor.setup()!
	x.page_url = x.root + x.group(1) + '/'
}

fn (mut x HiperdexArtist) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x HiperdexArtist) chapters(page string) ![]Value {
	mut results := []Value{}
	for info in text.extract_iter(page, 'id="manga-item-', '<img') {
		results << extractor.chapter(text.extr(info, 'href="', '"'), value.new_dict())
	}
	return results
}
