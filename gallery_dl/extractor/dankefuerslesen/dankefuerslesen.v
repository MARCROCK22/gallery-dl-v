// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://danke.moe/
module dankefuerslesen

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?danke\.moe'

// site is what the classes have in common.
const site = Class{
	category: 'dankefuerslesen'
	root:     'https://danke.moe'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'DankefuerslesenChapterExtractor'
		category: 'dankefuerslesen'
		root:     'https://danke.moe'
		pattern:  base_pattern + r'/read(?:er)?/(?:manga|series)/([\w-]+)/([\w-]+)'
		example:  'https://danke.moe/read/manga/TITLE/123/1/'
		new:      fn () Site {
			return &DankefuerslesenChapter{}
		}
	},
	Class{
		...site
		name:             'DankefuerslesenMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'DankefuerslesenChapterExtractor'
		reverse:          false
		pattern:          base_pattern + r'/read(?:er)?/(?:manga|series)/([\w-]+)'
		example:          'https://danke.moe/read/manga/TITLE/'
		new:              fn () Site {
			return &DankefuerslesenManga{}
		}
	},
]

// cached_manga is `self.cache(self._manga_info, slug)`.
fn cached_manga(mut x extractor.Extractor, slug string) !Value {
	return x.cache('dankefuerslesen._manga_info-${slug}', fn [mut x, slug] () !Value {
		return x.request_json('${x.root}/api/series/${slug}/')!
	})!
}

struct DankefuerslesenChapter {
	extractor.GalleryExtractor
mut:
	zip   bool
	files Value
	urls  string // what the names of the files are added to
}

fn (mut x DankefuerslesenChapter) init() ! {
	x.zip = x.config('zip', v(false)).truthy()
	if x.zip {
		x.filename_fmt = x.directory_fmt.last() + '.{extension}'
		x.directory_fmt = x.directory_fmt[..x.directory_fmt.len - 1].clone()
	}
}

fn (mut x DankefuerslesenChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x DankefuerslesenChapter) metadata(page string) !Value {
	slug := x.group(0)
	mut ch := x.group(1)
	mut base := x.base()
	manga := cached_manga(mut base, slug)!

	mut chapter, mut minor := ch, ''
	if ch.contains('-') {
		chapter, _, minor = text.rpartition(ch, '-')
		ch = ch.replace('-', '.')
		minor = '.' + minor
	}

	data := manga.at('chapters', ch)!
	groups := data.at('groups')!
	group_id := groups.keys()[0] or {
		return value.new_error('RuntimeError', 'generator raised StopIteration')
	}
	x.files = groups.at(group_id)!

	if !x.zip {
		x.urls = '${x.root}/media/manga/${slug}/chapters/${data.at('folder')!}/${group_id}/'
	}

	return value.dict({
		'manga':         manga.at('title')!
		'manga_slug':    manga.at('slug')!
		'author':        manga.at('author')!
		'artist':        manga.at('artist')!
		'description':   manga.at('description')!
		'title':         data.at('title')!
		'volume':        v(text.parse_int(data.at('volume')!))
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(minor)
		'group':         v(manga.at('groups', group_id)!.as_str('split')!.split(' & '))
		'group_id':      v(text.parse_int(group_id))
		'date':          v(dt.parse_ts(data.at('release_date', group_id)!))
		'lang':          util.none_
		'language':      util.none_
		'_http_headers': v({
			'Sec-Fetch-Dest': 'document'
			'Sec-Fetch-Mode': 'navigate'
			'Sec-Fetch-Site': 'none'
			'Sec-Fetch-User': '?1'
		})
	})
}

fn (mut x DankefuerslesenChapter) images(page string, emit Emit) ! {
	if x.zip {
		return
	}

	for file in x.files.iter()! {
		emit(extractor.image(x.urls + file.to_str()!))!
	}
}

fn (mut x DankefuerslesenChapter) assets(page string, emit Emit) ! {
	if x.zip {
		slug, ch := x.group(0), x.group(1)
		url := '${x.root}/api/download_chapter/${slug}/${ch}/'
		emit(v({
			'type':      'archive'
			'extension': 'zip'
			'url':       url
		}))!
	}
}

struct DankefuerslesenManga {
	extractor.MangaExtractor
}

fn (mut x DankefuerslesenManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x DankefuerslesenManga) chapters(page string) ![]Value {
	mut results := []Value{}

	mut x_ := x.base()
	manga := cached_manga(mut x_, x.group(0))!.copy()
	manga.set('lang', util.none_)
	manga.set('language', util.none_)

	base := '${x.root}/read/manga/${manga.at('slug')!}/'
	chapters := manga.at('chapters')!
	manga.delete('chapters')
	for key, data in chapters.items() {
		mut ch := key
		if ch.contains('.') {
			chapter, sep, minor := text.rpartition(ch, '.')
			ch = ch.replace('.', '-')
			data.set('chapter', text.parse_int(chapter))
			data.set('chapter_minor', sep + minor)
		} else {
			data.set('chapter', text.parse_int(ch))
			data.set('chapter_minor', '')
		}

		results << extractor.chapter('${base}${ch}/1/', manga.merge(data))
	}

	return results
}
