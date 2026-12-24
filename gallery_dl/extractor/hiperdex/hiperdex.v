// Copyright 2020-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hiperdex.com/
module hiperdex

import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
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

// manga_data gets the page of the manga unless there is one.
fn manga_data(mut x extractor.Extractor, manga string, first string) !Value {
	return x.cache('hiperdex.manga_data-${manga}', fn [mut x, manga, first] () !Value {
		page := if first == '' {
			x.request('${x.root}/manga/${manga}/')!.text()
		} else {
			first
		}
		return extract_manga(page)
	})!
}

fn extract_manga(page string) Value {
	mut extr := text.extract_from(page)

	return value.dict({
		'url':         v(text.unescape(extr.get('property="og:url" content="', '"')))
		'manga':       v(text.unescape(extr.get(' property="name" title="', '"')))
		'score':       v(text.parse_float(extr.get('id="averagerate">', '<')))
		'author':      v(text.remove_html(extr.get('class="author-content">', '</div>')))
		'artist':      v(text.remove_html(extr.get('class="artist-content">', '</div>')))
		'genre':       v(even(text.split_html(extr.get('class="genres-content">', '</div>'))))
		'type':        v(text.strip(extr.get('class="summary-content">', '<')))
		'release':     v(text.parse_int(text.remove_html(extr.get('class="summary-content">',
			'</div>'))))
		'status':      v(text.strip(extr.get('class="summary-content">', '<')))
		'description': v(text.remove_html(text.unescape(extr.get('<div class="description-summary">',
			'</div>'))))
		'language':    v('English')
		'lang':        v('en')
	})
}

// even is a[::2].
fn even(a []string) []string {
	mut res := []string{}
	for i, s in a {
		if i % 2 == 0 {
			res << s
		}
	}
	return res
}

fn chapter_data(mut x extractor.Extractor, manga string, chapter_string string) !Value {
	chapter, _, minor := text.partition(chapter_string.trim_string_left('chapter-'), '-')
	return manga_data(mut x, text.lower(manga), '')!.merge(value.dict({
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(if minor != '' && minor != 'end' { '.' + minor } else { '' })
	}))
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
	x.page_url = x.root + x.group(1) + '/'
}

fn (mut x HiperdexChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x HiperdexChapter) metadata(_ string) !Value {
	mut base := x.base()
	return chapter_data(mut base, x.manga, x.chapter)!
}

fn (mut x HiperdexChapter) images(page string, emit Emit) ! {
	for url in re.re(r'id="image-\d+"\s+(?:data-)?src="([^"]+)').findall(page) {
		emit(extractor.image(text.strip(url)))!
	}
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
	x.page_url = x.root + x.group(1) + '/'
}

fn (mut x HiperdexManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x HiperdexManga) chapters(page string) ![]Value {
	mut base := x.base()
	data := manga_data(mut base, x.manga, page)!
	x.page_url = data.at('url')!.str()

	headers := {
		'Accept':           '*/*'
		'X-Requested-With': 'XMLHttpRequest'
		'Origin':           x.root
		'Referer':          'https://' + text.quote(value.slice(x.page_url, 8))
	}
	html := x.request(x.page_url + 'ajax/chapters/', method: 'POST', headers: headers)!.text()

	mut results := []Value{}
	for item in text.extract_iter(html, '<li class="wp-manga-chapter', '</li>') {
		url := text.extr(item, 'href="', '"')
		_, _, chapter := text.rpartition(url.trim_right('/'), '/')
		results << extractor.chapter(url, chapter_data(mut base, x.manga, chapter)!)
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
