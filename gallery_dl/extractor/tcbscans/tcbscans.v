// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tcbscans.me/
module tcbscans

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:tcb(?:-backup\.bihar-mirchi|scans)|(?:tcb)?onepiecechapters)\.(?:com|me)'

// site is what the classes have in common.
const site = Class{
	category: 'tcbscans'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'TcbscansChapterExtractor'
		root:     'https://tcbonepiecechapters.com'
		category: 'tcbscans'
		pattern:  base_pattern + r'(/chapters/\d+/[^/?#]+)'
		example:  'https://tcbonepiecechapters.com/chapters/123/MANGA-chapter-123'
		new:      fn () Site {
			return &TcbscansChapter{}
		}
	},
	Class{
		...extractor.manga_class
		name:         'TcbscansMangaExtractor'
		root:         'https://tcbonepiecechapters.com'
		category:     'tcbscans'
		chapterclass: 'TcbscansChapterExtractor'
		pattern:      base_pattern + r'(/mangas/\d+/[^/?#]+)'
		example:      'https://tcbonepiecechapters.com/mangas/123/MANGA'
		new:          fn () Site {
			return &TcbscansManga{}
		}
	},
]

struct TcbscansChapter {
	extractor.GalleryExtractor
}

fn (mut x TcbscansChapter) setup() ! {
	x.root = text.root_from_url(x.url)
	x.GalleryExtractor.setup()!
}

fn (mut x TcbscansChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x TcbscansChapter) images(page string, emit Emit) ! {
	for url in text.extract_iter(page, '<img class="fixed-ratio-content" src="', '"') {
		emit(extractor.image(url))!
	}
}

fn (mut x TcbscansChapter) metadata(page string) !Value {
	manga, _, chapter_string := text.rpartition(text.extr(page, 'font-bold mt-8">', '</h1>'),
		' - Chapter ')
	chapter, sep, minor := text.partition(chapter_string, '.')
	return value.dict({
		'manga':         v(text.strip(text.unescape(manga)))
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(sep + minor)
		'lang':          v('en')
		'language':      v('English')
	})
}

struct TcbscansManga {
	extractor.MangaExtractor
}

fn (mut x TcbscansManga) setup() ! {
	x.root = text.root_from_url(x.url)
	x.MangaExtractor.setup()!
}

fn (mut x TcbscansManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x TcbscansManga) chapters(page string) ![]Value {
	data := value.dict({
		'manga':    v(text.unescape(text.extr(page, 'class="my-3 font-bold text-3xl">', '</h1>')))
		'lang':     v('en')
		'language': v('English')
	})

	mut results := []Value{}
	list := text.extr(page, 'class="col-span-2"', 'class="order-1')
	for item in text.extract_iter(list, '<a', '</a>') {
		url := text.extr(item, 'href="', '"')
		data.set('title', text.unescape(text.extr(item, 'text-gray-500">', '</div>')))
		_, _, chapter_string := text.rpartition(text.extr(item, 'font-bold">', '</div>'),
			' Chapter ')
		chapter, sep, minor := text.partition(chapter_string, '.')
		data.set('chapter', text.parse_int(chapter))
		data.set('chapter_minor', sep + minor)
		results << extractor.chapter(x.root + url, data.copy())
	}
	return results
}
