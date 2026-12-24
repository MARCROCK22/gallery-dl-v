// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.mangatown.com/
module mangatown

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?mangatown\.com'

// site is what the classes have in common.
const site = Class{
	category: 'mangatown'
	root:     'https://www.mangatown.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangatownChapterExtractor'
		category: 'mangatown'
		root:     'https://www.mangatown.com'
		pattern:  base_pattern + r'(/manga/[^/?#]+(?:/v0*(\d+))?/c(\d+[^/?#]*))'
		example:  'https://www.mangatown.com/manga/TITLE/c001/1.html'
		new:      fn () Site {
			return &MangatownChapter{}
		}
	},
	Class{
		...site
		name:             'MangatownMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangatownChapterExtractor'
		pattern:          base_pattern + '(/manga/[^/?#]+)'
		example:          'https://www.mangatown.com/manga/TITLE'
		new:              fn () Site {
			return &MangatownManga{}
		}
	},
]

struct MangatownChapter {
	extractor.GalleryExtractor
mut:
	part    string
	volume  string
	chapter string
	urlbase string
}

fn (mut x MangatownChapter) setup() ! {
	x.part, x.volume, x.chapter = x.group(0), x.group(1), x.group(2)
	x.urlbase = '${x.root}${x.part}/'
	x.page_url = x.urlbase + '1.html'
	x.images_lazy = true
}

fn (mut x MangatownChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x MangatownChapter) metadata(page string) !Value {
	manga, mut pos := text.extract(page, 'property="og:title" content="', '"')
	if pos == 0 {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}
	mut count, mut manga_id, mut chapter_id := '', '', ''
	count, pos = text.extract(page, 'total_pages = ', ';', pos)
	manga_id, pos = text.extract(page, 'series_id=', ';', pos)
	chapter_id, pos = text.extract(page, 'chapter_id=', ';', pos)

	chapter, dot, minor := text.partition(x.chapter, '.')

	return value.dict({
		'manga':         v(text.unescape(manga))
		'manga_id':      v(text.parse_int(manga_id))
		'volume':        v(text.parse_int(x.volume))
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(dot + minor)
		'chapter_id':    v(text.parse_int(chapter_id))
		'count':         v(text.parse_int(count))
		'lang':          v('en')
		'language':      v('English')
	})
}

fn (mut x MangatownChapter) images(first string, emit Emit) ! {
	mut page := first
	mut pnum := 1

	for {
		mut url := text.extr(page, 'id="image" src="', '"')
		if url == '' {
			url = text.extr(page, '<img src="', '"')
		}
		if url == '' {
			return
		}
		emit(extractor.image(text.ensure_http_scheme(url)))!
		pnum++
		page = x.request('${x.urlbase}${pnum}.html')!.text()
	}
}

struct MangatownManga {
	extractor.MangaExtractor
}

fn (mut x MangatownManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x MangatownManga) chapters(page string) ![]Value {
	mut results := []Value{}

	title_, pos := text.extract(page, '<title>', '</title>')
	if pos == 0 {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'partition'")
	}
	mut manga, _, _ := text.partition(title_, ' Manga')
	manga = text.unescape(manga.replace_once('Read ', ''))

	list, _ := text.extract(page, 'class="chapter_list"', '</ul>', pos)
	for ch in text.extract_iter(list, '<li>', '</li>') {
		path, path_end := text.extract(ch, '<a href="', '"')
		title, title_end := text.extract(ch, '<span>', '<', path_end)
		date, date_end := text.extract(ch, 'class="time">', '<', title_end)

		chapter, sep, minor := text.partition(text.extr(path, '/c', '/'), '.')

		if path_end == 0 {
			return value.new_error('TypeError',
				'can only concatenate str (not "NoneType") to str')
		}
		results << extractor.chapter(x.root + path, value.dict({
			'manga':         v(manga)
			'chapter':       v(text.parse_int(chapter))
			'chapter_minor': v(sep + minor)
			'title':         v(text.unescape(title))
			'date':          if date_end == title_end { value.none_ } else { v(date) }
			'lang':          v('en')
			'language':      v('English')
		}))
	}
	return results
}
