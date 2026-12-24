// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangaread.org/
module mangaread

import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category: 'mangaread'
	root:     'https://www.mangaread.org'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'MangareadChapterExtractor'
		category: 'mangaread'
		root:     'https://www.mangaread.org'
		pattern:  r'(?:https?://)?(?:www\.)?mangaread\.org(/manga/[^/?#]+/[^/?#]+)'
		example:  'https://www.mangaread.org/manga/MANGA/chapter-01/'
		new:      fn () Site {
			return &MangareadChapter{}
		}
	},
	Class{
		...site
		name:             'MangareadMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'MangareadChapterExtractor'
		pattern:          r'(?:https?://)?(?:www\.)?mangaread\.org(/manga/[^/?#]+)/?$'
		example:          'https://www.mangaread.org/manga/MANGA'
		new:              fn () Site {
			return &MangareadManga{}
		}
	},
]

fn parse_chapter_string(chapter_string string, data Value) ! {
	m := re.re(r'(?:(.+)\s*-\s*)?[Cc]hapter\s*(\d+)(\.\d+)?(?:\s*-\s*(.+))?').match_(text.strip(text.unescape(chapter_string))) or {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'groups'")
	}
	manga := if data.has('manga') { data.pop('manga') } else { v(text.strip(m.group(1))) }
	data.set('manga', manga)
	data.set('chapter', text.parse_int(m.group(2)))
	data.set('chapter_minor', m.group(3))
	data.set('title', m.group(4))
	data.set('lang', 'en')
	data.set('language', 'English')
}

struct MangareadChapter {
	extractor.GalleryExtractor
}

fn (mut x MangareadChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x MangareadChapter) metadata(page string) !Value {
	mut tags := []string{}
	for i, tag in text.split_html(text.extr(page, 'class="wp-manga-tags-list">', '</div>')) {
		if i % 2 == 0 {
			tags << tag
		}
	}
	data := value.dict({
		'tags': v(tags)
	})
	info := text.extr(page, '<h1 id="chapter-heading">', '</h1>')
	if info == '' {
		return exception.not_found('chapter')
	}
	parse_chapter_string(info, data)!
	return data
}

fn (mut x MangareadChapter) images(page string, emit Emit) ! {
	content := text.extr(page, '<div class="reading-content">', '<div class="entry-header')
	for img in text.extract_iter(content, '<img id="image-', '>') {
		emit(extractor.image(text.strip(text.extr(img, 'src="', '"'))))!
	}
}

struct MangareadManga {
	extractor.MangaExtractor
}

fn (mut x MangareadManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x MangareadManga) chapters(page string) ![]Value {
	if page.contains('class="error404') {
		return exception.not_found('manga')
	}
	data := x.metadata(page)!
	mut results := []Value{}
	for chapter in text.extract_iter(page, '<li class="wp-manga-chapter', '</li>') {
		url, pos := text.extract(chapter, '<a href="', '"')
		info, end := text.extract(chapter, '>', '</a>', pos)
		if end == pos {
			return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
		}
		parse_chapter_string(info, data)!
		results << extractor.chapter(url, data.copy())
	}
	return results
}

fn (mut x MangareadManga) metadata(page string) !Value {
	mut extr := text.extract_from(text.extr(page, 'class="summary_content">', 'class="manga-action"'))
	manga := text.strip(text.extr(page, '<h1>', '</h1>'))
	start := page.index('summary__content') or {
		return value.new_error('ValueError', 'substring not found')
	}
	description, _ := text.extract(page, '>', '</div>', start)
	return value.dict({
		'manga':       v(manga)
		'description': v(text.unescape(text.remove_html(description)))
		'rating':      v(text.parse_float(text.strip(extr.get('total_votes">', '</span>'))))
		'manga_alt':   v(text.remove_html(extr.get('Alternative\t\t</h5>\n\t</div>', '</div>')).split('; '))
		'author':      v(text.extract_iter(extr.get('class="author-content">', '</div>'),
			'"tag">', '</a>'))
		'artist':      v(text.extract_iter(extr.get('class="artist-content">', '</div>'),
			'"tag">', '</a>'))
		'genres':      v(text.extract_iter(extr.get('class="genres-content">', '</div>'),
			'"tag">', '</a>'))
		'type':        v(text.remove_html(extr.get('\tType\t', '\n</div>')))
		'release':     v(text.parse_int(text.remove_html(extr.get('\tRelease\t', '\n</div>'))))
		'status':      v(text.remove_html(extr.get('\tStatus\t', '\n</div>')))
	})
}
