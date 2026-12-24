// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://rawkuma.net/
module rawkuma

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?rawkuma\.(?:net|com)'

// site is what the classes have in common.
const site = Class{
	category: 'rawkuma'
	root:     'https://rawkuma.net'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:        'RawkumaChapterExtractor'
		category:    'rawkuma'
		archive_fmt: '{chapter_id}_{page}'
		root:        'https://rawkuma.net'
		pattern:     base_pattern + r'(/manga/[^/?#]+/chapter-\d+(?:.\d+)?\.(\d+))'
		example:     'https://rawkuma.net/manga/7TITLE/chapter-123.321'
		new:         fn () Site {
			return &RawkumaChapter{}
		}
	},
	Class{
		...site
		name:             'RawkumaMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'RawkumaChapterExtractor'
		pattern:          base_pattern + '/manga/([^/?#]+)'
		example:          'https://rawkuma.net/manga/TITLE/'
		new:              fn () Site {
			return &RawkumaManga{}
		}
	},
]

struct RawkumaChapter {
	extractor.GalleryExtractor
}

fn (mut x RawkumaChapter) setup() ! {
	x.page_url = '${x.root}${x.group(0)}/'
}

fn (mut x RawkumaChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x RawkumaChapter) metadata(page string) !Value {
	manga, _, chapter_string := text.rpartition(text.extr(page, '<title>', '<'), ' Chapter ')
	chapter, sep, minor := text.partition(chapter_string.all_before(' &#8211; '), '.')

	return value.dict({
		'manga':         v(text.unescape(manga))
		'manga_id':      v(text.parse_int(text.extr(page, 'manga_id=', '&')))
		'chapter':       v(text.parse_int(chapter))
		'chapter_minor': v(sep + minor)
		'chapter_id':    v(text.parse_int(x.group(-1)))
		// 'title': text.unescape(title)
		'date':          v(dt.parse_iso(text.extr(page, 'datetime="', '"')))
		'lang':          v('ja')
		'language':      v('Japanese')
	})
}

fn (mut x RawkumaChapter) images(page string, emit Emit) ! {
	for url in re.re(r'<img src=["\x27]([^"\x27]+)').findall(page) {
		emit(extractor.image(url))!
	}
}

struct RawkumaManga {
	extractor.MangaExtractor
}

fn (mut x RawkumaManga) setup() ! {
	x.MangaExtractor.setup()!
	x.page_url = '${x.root}/manga/${x.group(0)}/'
}

fn (mut x RawkumaManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x RawkumaManga) chapters(page string) ![]Value {
	manga := text.unescape(text.extr(page, '<title>', ' &#8211; '))
	manga_id := text.parse_int(text.extr(page, 'manga_id=', '&'))

	url := x.root + '/wp-admin/admin-ajax.php'
	params := value.dict({
		'manga_id': v(manga_id)
		'page':     v('1')
		'action':   v('chapter_list')
	})
	headers := {
		'HX-Request':     'true'
		'HX-Trigger':     'chapter-list'
		'HX-Target':      'chapter-list'
		'HX-Current-URL': x.page_url
		'Sec-Fetch-Dest': 'empty'
		'Sec-Fetch-Mode': 'cors'
		'Sec-Fetch-Site': 'same-origin'
	}
	html := x.request(url, params: params, headers: headers)!.text()

	mut results := []Value{}
	for href in text.extract_iter(html, '<a href="', '"') {
		_, _, name := text.rpartition(href, '-')
		info := value.slice(name, 0, -1)
		chapter_string, _, chapter_id := text.rpartition(info, '.')
		chapter, sep, minor := text.partition(chapter_string, '.')

		results << extractor.chapter(href, value.dict({
			'manga':         v(manga)
			'manga_id':      v(manga_id)
			'chapter':       v(text.parse_int(chapter))
			'chapter-minor': v(sep + minor)
			'chapter_id':    v(text.parse_int(chapter_id))
		}))
	}
	return results
}
