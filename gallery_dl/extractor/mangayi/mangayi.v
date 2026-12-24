// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangayi.com/
module mangayi

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?mangayi\.com'

// site is what the classes have in common.
const site = Class{
	category: 'mangayi'
	root:     'https://mangayi.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangayiChapterExtractor'
		category: 'mangayi'
		root:     'https://mangayi.com'
		pattern:  base_pattern + r'(/read/[^/?#]+/(?:v(\d+)/)?chapter/\d+[^/?#]*)'
		example:  'https://mangayi.com/read/TITLE/chapter/1/'
		new:      fn () Site {
			return &MangayiChapter{}
		}
	},
	Class{
		...site
		name:             'MangayiMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangayiChapterExtractor'
		pattern:          base_pattern + '(/read/[^/?#]+)'
		example:          'https://mangayi.com/read/TITLE/'
		new:              fn () Site {
			return &MangayiManga{}
		}
	},
]

// schema is the JSON-LD data of a type in a page.
fn schema(page string, typ string) !Value {
	return util.json_loads('{' + text.extr(page, '","@type":"${typ}",', '</script>'))!
}

struct MangayiChapter {
	extractor.GalleryExtractor
}

fn (mut x MangayiChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x MangayiChapter) metadata(page string) !Value {
	data := schema(page, 'ComicIssue')!
	chapter, dot, minor := text.partition(data.at('issueNumber')!.as_str('partition')!, '.')
	manga := data.at('isPartOf', 'name')!
	_, _, title := text.partition(data.at('name')!.as_str('partition')!, ':')

	return value.dict({
		'manga':         manga
		'title':         v(text.strip(title))
		'volume':        v(text.parse_int(x.group(1)))
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(dot + minor)
		'date':          v(dt.parse_iso(data.at('datePublished')!))
		'lang':          data.at('inLanguage')!
	})
}

fn (mut x MangayiChapter) images(page string, emit Emit) ! {
	data := schema(page, 'MediaGallery')!
	for image in data.at('associatedMedia')!.iter()! {
		emit(extractor.image(text.ensure_http_scheme(image.at('url')!.str())))!
	}
}

struct MangayiManga {
	extractor.MangaExtractor
}

fn (mut x MangayiManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x MangayiManga) chapters(page string) ![]Value {
	manga := schema(page, 'ComicSeries')!.at('name')!
	data := schema(page, 'ItemList')!

	mut results := []Value{}
	for ch in data.at('itemListElement')!.iter()! {
		url := ch.at('url')!.as_str('rfind')!
		// the last part of the path, without the slash at its end
		start := (value.slice(url, 0, -2).last_index('/') or { -1 }) + 1
		chapter, sep, minor := text.partition(value.slice(url[start..], 0, -1), '-')
		_, _, title := text.partition(ch.at('name')!.as_str('partition')!, ':')

		results << extractor.chapter(url, value.dict({
			'manga':         manga
			'chapter':       v(text.parse_int(chapter))
			'chapter_minor': v(sep + minor)
			'title':         v(text.strip(title))
			'lang':          v('en')
		}))
	}
	return results
}
