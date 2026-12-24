// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://asurascans.com/
module asurascans

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?asurascans\.com'

// site is what the classes have in common.
const site = Class{
	category:       'asurascans'
	root:           'https://asurascans.com'
	cookies_domain: '.asurascans.com'
	browser:        'firefox'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:           'AsurascansChapterExtractor'
		category:       'asurascans'
		root:           'https://asurascans.com'
		cookies_domain: '.asurascans.com'
		browser:        'firefox'
		pattern:        base_pattern + '(/comics/[^/?#]+/chapters?/[^/?#]+)'
		example:        'https://asurascans.com/comics/TITLE/chapter/1'
		new:            fn () Site {
			return &AsurascansChapter{}
		}
	},
	Class{
		...site
		name:             'AsurascansMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'AsurascansChapterExtractor'
		pattern:          base_pattern + '(/comics/[^/?#]+)/?\$'
		example:          'https://asurascans.com/comics/TITLE'
		new:              fn () Site {
			return &AsurascansManga{}
		}
	},
]

// extract_islands collects the properties of the Astro islands of a page.
fn extract_islands(page string) []Value {
	mut results := []Value{}
	for m in re.re(r'<astro-island[^>]*props="([^"]+)').finditer(page) {
		raw := util.json_loads(text.unescape(m.group(1))) or { continue }
		if raw.is_dict() {
			results << unastro(raw) or { continue }
		}
	}
	return results
}

fn parse_chapter_number(number Value) (i64, string) {
	if number.is_none() {
		return 0, ''
	}
	chapter, sep, minor := text.partition(number.str(), '.')
	return text.parse_int(chapter), if minor == '0' { '' } else { sep + minor }
}

struct AsurascansChapter {
	extractor.GalleryExtractor
mut:
	props Value
}

fn (mut x AsurascansChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x AsurascansChapter) metadata(page string) !Value {
	islands := extract_islands(page)
	if islands.len == 0 {
		return exception.abort('Unable to find chapter data')
	}
	x.props = islands[0]
	props := x.props

	chapter, minor := parse_chapter_number(props.get('chapterNumber'))

	if props.get('isLocked').truthy() && !props.get('pages').truthy() {
		x.log.warning('Chapter ${chapter}${minor} is locked (premium/login required)')
	}

	return value.dict({
		'manga':         props.get('seriesName').or_(v(''))
		'manga_id':      props.get('seriesId')
		'chapter_id':    props.get('chapterId')
		'chapter':       v(chapter)
		'chapter_minor': v(minor)
		'title':         props.get('chapterTitle').or_(v(''))
		'date':          v(dt.parse_iso(props.get('chapterPublishedAt')))
		'locked':        v(props.get('isLocked').truthy())
		'premium':       v(props.get('isPremium').truthy())
		'lang':          v('en')
	})
}

fn (mut x AsurascansChapter) images(_ string, emit Emit) ! {
	pages := x.props.get('pages')
	if !pages.truthy() {
		return
	}
	for page in pages.iter()! {
		if !page.truthy() {
			continue
		}
		url := page.get('url')
		if url.truthy() {
			emit(extractor.image(url.str(), page))!
		}
	}
}

struct AsurascansManga {
	extractor.MangaExtractor
}

fn (mut x AsurascansManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x AsurascansManga) chapters(page string) ![]Value {
	mut series_meta := value.new_dict()
	mut raw_chapters := value.none_

	for props in extract_islands(page) {
		if props.has('title') && props.has('genres') {
			genres := value.new_list()
			for genre in props.get('genres').or_(value.new_list()).iter()! {
				if genre.is_dict() && genre.has('name') {
					genres.push(genre.get('name'))
				}
			}
			series_meta = value.dict({
				'manga':    props.get('title').or_(v(''))
				'manga_id': props.get('seriesId')
				'author':   props.get('author').or_(v(''))
				'artist':   props.get('artist').or_(v(''))
				'status':   props.get('status').or_(v(''))
				'type':     props.get('type').or_(v(''))
				'lang':     v('en')
				'genres':   genres
			})
		} else if props.has('chapters') {
			raw_chapters = props.get('chapters').or_(value.new_list())
		}
	}

	if raw_chapters.is_none() {
		return exception.abort('Unable to find chapters')
	}

	mut results := []Value{}
	base := x.page_url + '/chapter/'
	for ch in raw_chapters.iter()! {
		num := ch.get('number')
		if !ch.is_dict() || num.is_none() {
			continue
		}

		chapter, minor := parse_chapter_number(num)
		results << extractor.chapter(base + num.str(), series_meta.merge(value.dict({
			'chapter':       v(chapter)
			'chapter_minor': v(minor)
			'chapter_id':    ch.get('id').or_(v(0))
			'title':         ch.get('title').or_(v(''))
			'premium':       v(ch.get('is_premium').truthy())
			'date':          v(dt.parse_iso(ch.get('published_at')))
		})))
	}
	return results
}

// unastro replaces the [type, value] pairs with which Astro serializes properties.
fn unastro(data Value) !Value {
	mut val := data
	if val.is_list() {
		if val.idx(0)!.truthy() {
			res := value.new_list()
			for item in val.idx(1)!.iter()! {
				res.push(unastro(item)!)
			}
			return res
		}
		if val.len() < 2 {
			return value.none_
		}
		val = val.idx(1)!
	}
	if val.is_dict() {
		for key, item in val.items() {
			val.set(key, unastro(item)!)
		}
	}
	return val
}
