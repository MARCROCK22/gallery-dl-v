// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://kaliscan.me/
module kaliscan

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?kaliscan\.me'

// site is what the classes have in common.
const site = Class{
	category: 'kaliscan'
	root:     'https://kaliscan.me'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'KaliscanChapterExtractor'
		category: 'kaliscan'
		root:     'https://kaliscan.me'
		pattern:  base_pattern + r'(/manga/([\w-]+)/chapter-([\d.]+))'
		example:  'https://kaliscan.me/manga/ID-MANGA/chapter-1'
		new:      fn () Site {
			return &KaliscanChapter{}
		}
	},
	Class{
		...site
		name:             'KaliscanMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'KaliscanChapterExtractor'
		pattern:          base_pattern + r'(/manga/([\w-]+))/?$'
		example:          'https://kaliscan.me/manga/ID-MANGA'
		new:              fn () Site {
			return &KaliscanManga{}
		}
	},
]

// manga_data gets the page of the manga unless there is one.
fn manga_data(mut x extractor.Extractor, manga_slug string, first ?string) !Value {
	return x.cache('kaliscan.manga_data-${manga_slug}', fn [mut x, manga_slug, first] () !Value {
		page := first or { x.request('${x.root}/manga/${manga_slug}')!.text() }
		return extract_manga(manga_slug, page)
	})!
}

fn extract_manga(manga_slug string, page string) Value {
	mut extr := text.extract_from(page)

	manga_id := text.parse_int(extr.get('bookId =', ';'))
	title := text.unescape(extr.get('<h1>', '<'))
	titles := extr.get('<h2>', '<')
	alt_titles := if titles != '' { titles.split(',').map(text.strip(it)) } else { []string{} }

	author := text.remove_html(extr.get('Authors :</strong>', '</p>'))
	status := text.remove_html(extr.get('Status :</strong>', '</p>'))
	genres := text.split_html(extr.get('Genres :</strong>', '</p>')).map(it.trim(' ,'))

	mut descr := extr.get('class="content"', '<div class="readmore"')
	if descr != '' {
		descr = text.strip(text.remove_html(descr.all_after('>')))
	}

	return value.dict({
		'manga':        v(title)
		'manga_id':     v(manga_id)
		'manga_slug':   v(manga_slug)
		'manga_titles': v(alt_titles)
		'author':       v(author)
		'status':       v(status)
		'genres':       v(genres)
		'description':  v(descr)
		'lang':         v('en')
		'language':     v('English')
	})
}

struct KaliscanChapter {
	extractor.GalleryExtractor
}

fn (mut x KaliscanChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x KaliscanChapter) metadata(page string) !Value {
	mut extr := text.extract_from(page)

	manga_id := text.parse_int(extr.get('bookId =', ';'))
	extr.get('bookSlug =', ';')
	chapter_id := text.parse_int(extr.get('chapterId =', ';'))
	extr.get('chapterSlug =', ';')
	chapter_number := extr.get('chapterNumber =', ';').trim(' "\'')

	chapter, sep, minor := text.partition(chapter_number, '.')

	mut base := x.base()
	data := manga_data(mut base, x.group(1), none)!.merge(value.dict({
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(sep + minor)
		'chapter_id':    v(chapter_id)
	}))
	if manga_id != 0 && !data.at('manga_id')!.truthy() {
		data.set('manga_id', manga_id)
	}
	return data
}

fn (mut x KaliscanChapter) images(page string, emit Emit) ! {
	for part in text.extr(page, 'var chapImages = "', '"').split(',') {
		url := text.strip(part)
		if url != '' {
			emit(extractor.image(url))!
		}
	}
}

struct KaliscanManga {
	extractor.MangaExtractor
}

fn (mut x KaliscanManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x KaliscanManga) chapters(page string) ![]Value {
	mut base := x.base()
	data := manga_data(mut base, x.group(1), page)!

	chapter_list := text.extr(page, 'id="chapter-list">', '</ul>')
	if chapter_list == '' {
		// upstream returns a tuple, which has no reverse()
		if x.reverse {
			return value.new_error('AttributeError', "'tuple' object has no attribute 'reverse'")
		}
		return []
	}

	mut results := []Value{}
	for li in text.extract_iter(chapter_list, '<li', '</li>') {
		mut url := text.extr(li, 'href="', '"')
		if url == '' {
			continue
		}
		if url.starts_with('/') {
			url = x.root + url
		}

		_, _, chapter_string := text.rpartition(url, '/chapter-')
		chapter, sep, minor := text.partition(chapter_string, '.')

		results << extractor.chapter(url, value.dict({
			'chapter':       v(text.parse_int(chapter))
			'chapter_minor': v(sep + minor)
		}).merge(data))
	}
	return results
}
