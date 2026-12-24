// Copyright 2016-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for FoOlSlide based sites
module foolslide

import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_dict, v }

const family = extractor.new_family('foolslide', [])

// site is what the classes have in common.
const site = Class{
	basecategory: 'foolslide'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'FoolslideChapterExtractor'
		subcategory:   'chapter'
		directory_fmt: ['{category}', '{manga}', '{chapter_string}']
		filename_fmt:  '{manga}_c{chapter:>03}{chapter_minor:?//}_{page:>03}.{extension}'
		archive_fmt:   '{id}'
		pattern:       r'(/read/[^/?#]+/[a-z-]+/\d+/\d+(?:/\d+)?)'
		example:       'https://read.powermanga.org/read/MANGA/en/0/123/'
		new:           fn () Site {
			return &FoolslideChapter{}
		}
	},
	Class{
		...extractor.manga_class
		name:         'FoolslideMangaExtractor'
		basecategory: 'foolslide'
		family:       family
		pattern:      '(/series/[^/?#]+)'
		example:      'https://read.powermanga.org/series/MANGA/'
		new:          fn () Site {
			return &FoolslideManga{}
		}
	},
]

struct Foolslide {
	extractor.Extractor
mut:
	page_url string
}

fn (mut x Foolslide) setup() ! {
	x.page_url = x.root + x.group(-1)
}

fn (mut x Foolslide) init() ! {
	x.on_request = fn [mut x] (url string, _ RequestArgs) !&http.Response {
		return x.base_request(url,
			encoding: 'utf-8'
			method:   'POST'
			data:     v({
				'adult': 'true'
			})
		)!
	}
}

fn parse_chapter_url(url string, data Value) !Value {
	_, _, path := text.partition(url, '/read/')
	info := path.trim_right('/').split('/')
	if info.len < 4 {
		return value.new_error('IndexError', 'list index out of range')
	}
	lang := info[1].all_before('-')
	language := util.code_to_language(lang)
	data.set('lang', lang)
	data.set('language', if language != '' { v(language) } else { value.none_ })
	data.set('volume', text.parse_int(info[2]))
	data.set('chapter', text.parse_int(info[3]))
	data.set('chapter_minor', if info.len >= 5 { '.' + info[4] } else { '' })
	_, _, title := text.partition(data.at('chapter_string')!.str(), ':')
	data.set('title', text.strip(title))
	return data
}

struct FoolslideChapter {
	Foolslide
}

fn (mut x FoolslideChapter) items() ! {
	page := x.request(x.page_url)!.text()
	data := x.metadata(page)!
	imgs := x.images(page)!

	data.set('count', imgs.len())
	data.set('chapter_id', text.parse_int(imgs.idx(0)!.at('chapter_id')!))

	x.yield_directory(data)!
	reverse := x.config('page-reverse').truthy()
	mut url := ?string(none)
	for i in 0 .. imgs.len() {
		index := if reverse { imgs.len() - 1 - i } else { i }
		image := imgs.idx(index)!
		data.set('page', index + 1)
		if image.has('url') {
			url = image.pop('url').str()
			if image.has('chapter_id') {
				image.delete('chapter_id')
				image.delete('thumb_url')
			}
		}
		for key in ['height', 'id', 'size', 'width'] {
			image.set(key, text.parse_int(image.at(key)!))
		}
		data.update(image)
		text.nameext_from_url(data.at('filename')!.str(), data)
		x.yield_url(url or {
			return value.new_error('UnboundLocalError', "local variable 'url' referenced before assignment")
		}, data)!
	}
}

fn (mut x FoolslideChapter) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	extr.get('<h1 class="tbtitle dnone">', '')
	data := new_dict()
	data.set('manga', text.strip(text.unescape(extr.get('title="', '"'))))
	data.set('chapter_string', text.unescape(extr.get('title="', '"')))
	return parse_chapter_url(x.page_url, data)!
}

fn (mut x FoolslideChapter) images(page string) !Value {
	return util.json_loads(text.extr(page, 'var pages = ', ';'))!
}

struct FoolslideManga {
	Foolslide
}

fn (mut x FoolslideManga) items() ! {
	page := x.request(x.page_url)!.text()

	mut chapters := x.chapters(page)!
	if !x.config('chapter-reverse', v(false)).truthy() {
		chapters = chapters.reverse()
	}

	for ch in chapters {
		data := ch.idx(1)!
		data.set('_extractor', 'FoolslideChapterExtractor')
		x.yield_queue(ch.idx(0)!.str(), data)!
	}
}

fn (mut x FoolslideManga) chapters(page string) ![]Value {
	mut extr := text.extract_from(page)
	manga := text.strip(text.unescape(extr.get('<h1 class="title">', '</h1>')))
	author := extr.get('<b>Author</b>: ', '<br')
	artist := extr.get('<b>Artist</b>: ', '<br')

	mut results := []Value{}
	for {
		url := extr.get('<div class="title"><a href="', '"')
		if url == '' {
			return results
		}
		data := new_dict()
		data.set('manga', manga)
		data.set('author', author)
		data.set('artist', artist)
		data.set('chapter_string', extr.get('title="', '"'))
		data.set('group', extr.get('title="', '"'))
		results << extractor.chapter(url, parse_chapter_url(url, data)!)
	}
	return results
}
