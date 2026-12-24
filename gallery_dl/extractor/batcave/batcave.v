// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://batcave.biz/
module batcave

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?batcave\.biz'

// site is what the classes have in common.
const site = Class{
	category: 'batcave'
	root:     'https://batcave.biz'
}

pub const classes = [
	Class{
		...site
		name:          'BatcaveIssueExtractor'
		subcategory:   'issue'
		directory_fmt: ['{category}', '{comic}', '{issue|issue_string:>03}']
		filename_fmt:  '{comic}_{issue|issue_string:>03}_{page:>03}.{extension}'
		archive_fmt:   '{issue_id}_{page}'
		enum_key:      'page'
		pattern:       base_pattern + r'(/reader/\d+/\d+)'
		example:       'https://batcave.biz/reader/12345/123'
		new:           fn () Site {
			return &BatcaveIssue{}
		}
	},
	Class{
		...site
		name:             'BatcaveComicExtractor'
		subcategory:      'comic'
		categorytransfer: true
		chapterclass:     'BatcaveIssueExtractor'
		pattern:          base_pattern + r'(/\d+(?:-[\w-]*)?\.html)'
		example:          'https://batcave.biz/12345-SLUG.html'
		new:              fn () Site {
			return &BatcaveComic{}
		}
	},
]

fn extract_window_data(html string) !Value {
	data := text.extr(html, '>window.__DATA__ = {', '};')
	return util.json_loads('{' + data + '}')!
}

struct BatcaveIssue {
	extractor.GalleryExtractor
mut:
	data Value
}

fn (mut x BatcaveIssue) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x BatcaveIssue) metadata(page string) !Value {
	x.data = extract_window_data(page)!

	comic := x.data.at('post_title')!
	comic_id := x.data.at('news_id')!
	chapter_id := x.data.at('chapter_id')!

	mut inum := i64(0)
	mut issue := ''
	for chapter in x.data.at('chapters')!.iter()! {
		if chapter.get('id') != chapter_id {
			continue
		}
		title := chapter.get('title')
		if !title.truthy() {
			// upstream does not set the number of an issue without a title
			return value.new_error('UnboundLocalError',
				"local variable 'inum' referenced before assignment")
		}
		issue = title.as_str('rpartition')!
		_, sep, number := text.rpartition(issue, ' Issue #')
		if sep != '' {
			issue = 'Issue #' + number
			inum = text.parse_int(number)
		} else {
			// what comes after 'YEAR) ', or upstream's `issue[-1+2:]`
			_, paren, rest := text.partition(issue, ')')
			issue = value.slice(if paren != '' { rest } else { issue }, 1)
		}
		break
	}

	return value.dict({
		'comic':        comic
		'comic_id':     comic_id
		'issue':        v(inum)
		'issue_id':     chapter_id
		'issue_string': v(issue)
		'lang':         v(text.extr(page, '"inLanguage":"', '"'))
		'date':         v(dt.parse_iso(text.extr(page, '"datePublished":"', '"')))
	})
}

fn (mut x BatcaveIssue) images(_ string, emit Emit) ! {
	for url in x.data.at('images')!.iter()! {
		emit(extractor.image(url.str()))!
	}
}

struct BatcaveComic {
	extractor.MangaExtractor
}

fn (mut x BatcaveComic) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x BatcaveComic) chapters(page string) ![]Value {
	data := extract_window_data(page)!
	base := '${x.root}/reader/${data.at('news_id')!}/'
	mut results := []Value{}
	for chapter in data.at('chapters')!.iter()! {
		results << extractor.chapter(base + chapter.at('id')!.str(), chapter)
	}
	return results
}
