// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://ww2.mangafreak.me/
module mangafreak

import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:ww[\dw]\.)?mangafreak\.me'

// site is what the classes have in common.
const site = Class{
	reverse:  false
	category: 'mangafreak'
	root:     'https://ww3.mangafreak.me'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangafreakChapterExtractor'
		category: 'mangafreak'
		root:     'https://ww3.mangafreak.me'
		pattern:  base_pattern + r'(/Read1_([^/?#]+)_((\d+)([a-z])?))'
		example:  'https://ww2.mangafreak.me/Read1_Onepunch_Man_1'
		new:      fn () Site {
			return &MangafreakChapter{}
		}
	},
	Class{
		...site
		name:             'MangafreakMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangafreakChapterExtractor'
		pattern:          base_pattern + '(/Manga/([^/?#]+))'
		example:          'https://ww2.mangafreak.me/Manga/Onepunch_Man'
		new:              fn () Site {
			return &MangafreakManga{}
		}
	},
]

struct MangafreakChapter {
	extractor.GalleryExtractor
}

fn (mut x MangafreakChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x MangafreakChapter) metadata(page string) !Value {
	manga := text.extr(page, '<title>Read ', ' Chapter ')
	_, _, title := text.partition(text.extr(page, 'selected="selected">', '<'), ': ')

	return value.dict({
		'manga':          v(text.unescape(manga))
		'manga_slug':     v(x.group(1))
		'title':          v(text.unescape(title))
		'chapter':        v(text.parse_int(x.group(3)))
		'chapter_minor':  v(x.group(4))
		'chapter_string': v(x.group(2))
		'lang':           v('en')
		'language':       v('English')
	})
}

fn (mut x MangafreakChapter) images(page string, emit Emit) ! {
	base := 'https://images.mangafreak.me/mangas/'
	for path in text.extract_iter(page, 'src="' + base, '"') {
		emit(extractor.image(base + path))!
	}
}

struct MangafreakManga {
	extractor.MangaExtractor
}

fn (mut x MangafreakManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x MangafreakManga) chapters(page string) ![]Value {
	table := text.extr(page, '<table>', '</table>')
	if table == '' {
		// upstream returns a tuple, which has no reverse()
		if x.reverse {
			return value.new_error('AttributeError', "'tuple' object has no attribute 'reverse'")
		}
		return []
	}

	data := value.dict({
		'manga':      v(text.unescape(text.extr(page, '<title>', ' Manga')))
		'manga_slug': v(x.group(1))
		'lang':       v('en')
		'language':   v('English')
	})

	mut results := []Value{}
	for row in text.extract_iter(table, '<tr>', '</tr>') {
		href := text.extr(row, '<a href="', '"')
		if href == '' {
			continue
		}
		url := x.root + href
		_, _, chapter_string := text.rpartition(href, '_')
		m := re.re(r'(\d+)(\w*)').match_(chapter_string) or {
			return value.new_error('AttributeError', "'NoneType' object has no attribute 'groups'")
		}
		_, _, title := text.partition(text.extr(row, '">', '<'), ' - ')
		results << extractor.chapter(url, value.dict({
			'chapter':        v(text.parse_int(m.group(1)))
			'chapter_minor':  v(m.group(2))
			'chapter_string': v(chapter_string)
			'title':          v(text.unescape(title))
		}).merge(data))
	}
	return results
}
