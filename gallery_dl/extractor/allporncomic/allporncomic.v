// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://allporncomic.com/
module allporncomic

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?allporncomic\.com'

// site is what the classes have in common.
const site = Class{
	category: 'allporncomic'
	root:     'https://allporncomic.com'
}

pub const classes = [
	Class{
		...site
		name:          'AllporncomicChapterExtractor'
		subcategory:   'chapter'
		directory_fmt: ['{category}', '{path[:-1]:I}', '{title}']
		filename_fmt:  '{page:>03}.{extension}'
		archive_fmt:   '{manga_id}_{chapter_id}_{page}'
		enum_key:      'page'
		pattern:       base_pattern + r'(/porncomic/([^/?#]+)/(\d+(?:-\d+)?)?([^/?#]+))'
		example:       'https://allporncomic.com/porncomic/MANGA/123-TITLE/'
		new:           fn () Site {
			return &AllporncomicChapter{}
		}
	},
	Class{
		...site
		name:             'AllporncomicMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'AllporncomicChapterExtractor'
		pattern:          base_pattern + '/porncomic/([^/?#]+)'
		example:          'https://allporncomic.com/porncomic/MANGA/'
		new:              fn () Site {
			return &AllporncomicManga{}
		}
	},
	Class{
		...site
		name:        'AllporncomicTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'(/(?:porncomic-)?(?:genre|series|group|artist|characters)/[^/?#]+(?:/page/\d+)?)(/?\?[^#]+)?'
		example:     'https://allporncomic.com/porncomic-genre/GENRE/'
		new:         fn () Site {
			return &AllporncomicTag{}
		}
	},
]

fn manga_info(mut x extractor.Extractor, slug string, manga_page ?string) !Value {
	page := manga_page or {
		url := '${x.root}/porncomic/${slug}/'
		x.request(url)!.text()
	}
	mut extr := text.extract_from(page)

	lang := extr.get('property="og:locale" content="', '"')
	title := text.unescape(extr.get('property="og:title" content="', '"'))
	manga := re.re(r'(.+?)( \([^)]+\))?( \[[^\]]+\])?\s*$').match_(title)

	info := new_dict()
	info.set('description', text.unescape(extr.get('property="og:description" content="', '"')))
	info.set('manga', if m := manga { m.group(1) } else { '' })
	info.set('manga_slug', slug)
	info.set('manga_cover', extr.get('property="og:image" content="', '"'))
	info.set('manga_date', dt.parse_iso(extr.get('"datePublished":"', '"')))
	info.set('manga_date_updated', dt.parse_iso(extr.get('"dateModified":"', '"')))
	info.set('manga_id', text.parse_int(extr.get(' postid-', ' ')))
	info.set('rating', text.parse_float(extr.get('total_votes">', '<')))
	info.set('votes', text.parse_int(extr.get('id="countrate">', '<')))
	info.set('characters', links(extr.get('class="author-content">', '</div>')))
	info.set('parody', links(extr.get('class="author-content">', '</div>')))
	info.set('group', links(extr.get('class="author-content">', '</div>')))
	info.set('artist', links(extr.get('class="artist-content">', '</div>')))
	info.set('tags', links(extr.get('class="genres-content">', '</div>')))
	info.set('type', text.strip(extr.get('class="summary-content">', '<')))
	info.set('status', text.strip(extr.get('class="summary-content">', '<')))
	info.set('comments', text.parse_int(extr.get('<span>', ' ')))
	info.set('bookmarks', text.parse_int(extr.get('class="action_detail"><span>', ' ')))
	info.set('lang', lang.all_before('_'))
	return info
}

// links is `text.split_html(html)[::2]`: the texts without the commas between them.
fn links(html string) []string {
	mut res := []string{}
	for i, part in text.split_html(html) {
		if i % 2 == 0 {
			res << part
		}
	}
	return res
}

struct AllporncomicChapter {
	extractor.GalleryExtractor
mut:
	needle string
}

fn (mut x AllporncomicChapter) setup() ! {
	x.page_url = '${x.root}${x.group(0)}/'
}

fn (mut x AllporncomicChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x AllporncomicChapter) metadata(page string) !Value {
	manga_slug, title_slug := x.group(1), x.group(3)
	chapter, _, minor := text.partition(x.group(2), '-')

	mut media := ''
	if page.contains('<source src="') {
		media = 'video'
		x.needle = '<source src="'
	} else {
		media = 'image'
		x.needle = ' data-src="'
	}

	path := text.split_html(text.extr(page, '<ol class="breadcrumb', '</ol>'))
	if path.len == 0 {
		return value.new_error('IndexError', 'list index out of range')
	}
	mut title := re.re(r'^(?:\s*\d+(?:\.\d+)?\s*\.|\[[^\]]+\])\s').sub('', path.last())
	title = re.re(r'(?:\s+-)?(?:\s+[Cc]hapter \d+(?:\s+[Ee]xtras)?)?(?:\s+\([^)]+\))?(?:\s+(?:-\s+)?\[[^\]]+\])?\s*$').sub('',
		title)

	mut base := x.base()
	manga := x.cache('allporncomic._manga_info-${manga_slug}', fn [mut base, manga_slug] () !Value {
		return manga_info(mut base, manga_slug, none)!
	})!

	return manga.merge(value.dict({
		'path':          v(path#[3..])
		'media':         v(media)
		'title':         v(title)
		'title_slug':    v(title_slug.trim_left('-'))
		'chapter':       v(text.parse_int(chapter))
		'chapter_id':    v(text.parse_int(text.extr(page, 'manga_chapter_id" value="', '"')))
		'chapter_minor': v(if minor != '' { '.' + minor } else { '' })
	}))
}

fn (mut x AllporncomicChapter) images(page string, emit Emit) ! {
	for url in text.extract_iter(page, x.needle, '"') {
		emit(extractor.image(text.strip(url)))!
	}
}

struct AllporncomicManga {
	extractor.MangaExtractor
}

fn (mut x AllporncomicManga) setup() ! {
	x.MangaExtractor.setup()!
	x.page_url = '${x.root}/porncomic/${x.group(0)}/'
}

fn (mut x AllporncomicManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x AllporncomicManga) chapters(page string) ![]Value {
	slug := text.extr(page, '/porncomic/', '/')
	mut base := x.base()
	info := manga_info(mut base, slug, page)!

	mut results := []Value{}
	for ch in text.extract_iter(page, '<li class="wp-manga-chapter', '</li>') {
		url := text.extr(ch, ' href="', '"')
		data := info.merge(value.dict({
			// the first date of the page, for every chapter
			'date': v(dt.parse(text.extr(page, '<i>', '<'), '%B %d, %Y'))
		}))
		results << extractor.chapter(url, data)
	}
	return results
}

struct AllporncomicTag {
	extractor.Extractor
}

fn (mut x AllporncomicTag) items() ! {
	data := value.dict({
		'_extractor': v('AllporncomicMangaExtractor')
	})

	mut url := '${x.root}${x.group(0)}${if x.group(1) != '' { x.group(1) } else { '/' }}'
	for url != '' {
		page := x.request(url)!.text()

		for manga in text.extract_iter(page, 'id="manga-item-', '</div>') {
			x.yield_queue(text.extr(manga, ' href="', '"'), data)!
		}

		url = text.extr(page, '<link rel="next" href="', '"')
	}
}
