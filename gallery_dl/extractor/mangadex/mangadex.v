// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mangadex.org/
module mangadex

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?mangadex\.(?:org|cc)'

// site is what the classes have in common.
const site = Class{
	category:      'mangadex'
	directory_fmt: ['{category}', '{manga}',
		'{volume:?v/ />02}c{chapter:>03}{chapter_minor}{title:?: //}']
	filename_fmt:  '{manga}_c{chapter:>03}{chapter_minor}_{page:>03}.{extension}'
	archive_fmt:   '{chapter_id}_{page}'
	root:          'https://mangadex.org'
	useragent:     util.useragent_gallerydl
}

pub const classes = [
	Class{
		...site
		name:          'MangadexCoversExtractor'
		subcategory:   'covers'
		directory_fmt: ['{category}', '{manga}', 'Covers']
		filename_fmt:  '{volume:>02}_{lang}.{extension}'
		archive_fmt:   'c_{cover_id}'
		pattern:       base_pattern + r'/(?:title|manga)/(?!follows|feed$)([0-9a-f-]+)(?:/[^/?#]+)?\?tab=art'
		example:       'https://mangadex.org/title/01234567-89ab-cdef-0123-456789abcdef?tab=art'
		new:           fn () Site {
			return &MangadexCovers{}
		}
	},
	Class{
		...site
		name:        'MangadexChapterExtractor'
		subcategory: 'chapter'
		pattern:     base_pattern + '/chapter/([0-9a-f-]+)'
		example:     'https://mangadex.org/chapter/01234567-89ab-cdef-0123-456789abcdef'
		new:         fn () Site {
			return &MangadexChapter{}
		}
	},
	Class{
		...site
		name:        'MangadexMangaExtractor'
		subcategory: 'manga'
		pattern:     base_pattern + '/(?:title|manga)/(?!follows|feed\$)([0-9a-f-]+)'
		example:     'https://mangadex.org/title/01234567-89ab-cdef-0123-456789abcdef'
		new:         fn () Site {
			return &MangadexManga{}
		}
	},
	Class{
		...site
		name:        'MangadexFeedExtractor'
		subcategory: 'feed'
		pattern:     base_pattern + '/titles?/feed\$()'
		example:     'https://mangadex.org/title/feed'
		new:         fn () Site {
			return &MangadexFeed{}
		}
	},
	Class{
		...site
		name:        'MangadexFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + r'/titles?/follows(?:\?([^#]+))?$'
		example:     'https://mangadex.org/title/follows'
		new:         fn () Site {
			return &MangadexFollowing{}
		}
	},
	Class{
		...site
		name:        'MangadexListExtractor'
		subcategory: 'list'
		pattern:     base_pattern + r'/list/([0-9a-f-]+)(?:/[^/?#]*)?(?:\?tab=(\w+))?'
		example:     'https://mangadex.org/list/01234567-89ab-cdef-0123-456789abcdef/NAME'
		new:         fn () Site {
			return &MangadexList{}
		}
	},
	Class{
		...site
		name:        'MangadexAuthorExtractor'
		subcategory: 'author'
		pattern:     base_pattern + '/author/([0-9a-f-]+)'
		example:     'https://mangadex.org/author/01234567-89ab-cdef-0123-456789abcdef/NAME'
		new:         fn () Site {
			return &MangadexAuthor{}
		}
	},
]

// Mangadex is the base for mangadex extractors.
struct Mangadex {
	extractor.Extractor
mut:
	uuid string
	api  &MangadexAPI = unsafe { nil }
}

// ChapterCache has the metadata of chapters that were sent to their extractor.
@[heap]
struct ChapterCache {
	data Value = value.new_dict()
}

const chapter_cache = &ChapterCache{}

fn (mut x Mangadex) init() ! {
	x.uuid = x.group(0)
	mut base := x.base()
	x.api = new_api(mut base)!
}

// ChaptersSite is a site whose items() is items_chapters().
interface ChaptersSite {
	Site
mut:
	chapters(emit Emit) !
	transform(chapter Value) !Value
}

// MangaSite is a site whose items() is items_manga().
interface MangaSite {
	Site
mut:
	manga(emit Emit) !
}

fn items_chapters(mut s ChaptersSite) ! {
	mut x := s.base()
	s.chapters(fn [mut s, mut x] (chapter Value) ! {
		uuid := chapter.at('id')!.str()
		data := s.transform(chapter)!
		data.set('_extractor', 'MangadexChapterExtractor')
		chapter_cache.data.set(uuid, data)
		x.yield_queue('${x.root}/chapter/${uuid}', data)!
	})!
}

fn items_manga(mut s MangaSite) ! {
	mut x := s.base()
	data := value.dict({
		'_extractor': v('MangadexMangaExtractor')
	})
	s.manga(fn [mut x, data] (manga Value) ! {
		url := '${x.root}/title/${manga.at('id')!}'
		x.yield_queue(url, data)!
	})!
}

// relationships_of has the relationships of an item by their type.
fn relationships_of(item Value) !Value {
	relationships := value.new_dict()
	for rel in item.at('relationships')!.iter()! {
		relationships.setdefault(rel.at('type')!.str(), value.new_list()).push(rel)
	}
	return relationships
}

// names_of are the names in the attributes of relationships.
fn names_of(relationships Value) !Value {
	names := value.new_list()
	for rel in relationships.arr() {
		names.push(rel.at('attributes', 'name')!)
	}
	return names
}

// attributes_of has the attribute `key` of those relationships that have attributes.
fn attributes_of(relationships Value, key string) !Value {
	values := value.new_list()
	for rel in relationships.arr() {
		if rel.has('attributes') {
			values.push(rel.at('attributes', key)!)
		}
	}
	return values
}

// localized is the English text of a dict of languages, or the first one.
fn localized(texts Value) !Value {
	if !texts.is_dict() {
		return value.new_error('AttributeError',
			"'${texts.type_name()}' object has no attribute 'get'")
	}
	return texts.get('en').or_(texts.values()[0] or { v('') })
}

// manga_info_of is the metadata of the manga that a chapter or cover belongs to.
fn (mut x Mangadex) manga_info_of(relationships Value) !Value {
	manga := relationships.get('manga')
	if !manga.truthy() {
		return value.new_error('IndexError', 'list index out of range')
	}
	uuid := manga.idx(0)!.at('id')!.str()
	return x.cache('mangadex._manga_info-${uuid}', fn [mut x, uuid] () !Value {
		return x.manga_info(uuid)!
	})!
}

fn (mut x Mangadex) transform(chapter Value) !Value {
	relationships := relationships_of(chapter)!

	cattributes := chapter.at('attributes')!
	mut lang := cattributes.get('translatedLanguage')
	if lang.truthy() {
		lang = v(lang.str().all_before('-'))
	}

	mut chnum, mut sep, mut minor := '', '', ''
	if cattributes.at('chapter')!.truthy() {
		chnum, sep, minor = text.partition(cattributes.at('chapter')!.str(), '.')
	}

	return x.manga_info_of(relationships)!.merge(value.dict({
		'title':         cattributes.at('title')!
		'volume':        v(text.parse_int(cattributes.at('volume')!))
		'chapter':       v(text.parse_int(chnum))
		'chapter_minor': v(sep + minor)
		'chapter_id':    chapter.at('id')!
		'date':          v(dt.parse_iso(cattributes.at('publishAt')!))
		'group':         attributes_of(relationships.get('scanlation_group'), 'name')!
		'user':          attributes_of(relationships.get('user'), 'username')!
		'lang':          lang
		'count':         cattributes.at('pages')!
		'_external_url': cattributes.get('externalUrl')
	}))
}

fn (mut x Mangadex) manga_info(uuid string) !Value {
	manga := x.cache('mangadex.manga-${uuid}', fn [mut x, uuid] () !Value {
		return x.api.manga(uuid)!
	})!

	rel := relationships_of(manga)!
	mattr := manga.at('attributes')!

	titles := value.new_list()
	for t in mattr.get('altTitles').arr() {
		if t.len() == 0 {
			return value.new_error('KeyError', 'popitem(): dictionary is empty')
		}
		titles.push(t.values().last())
	}
	tags := value.new_list()
	for t in mattr.at('tags')!.iter()! {
		tags.push(t.at('attributes', 'name', 'en')!)
	}

	return value.dict({
		'manga':        localized(mattr.at('title')!)!
		'manga_id':     manga.at('id')!
		'manga_titles': titles
		'manga_date':   v(dt.parse_iso(mattr.get('createdAt')))
		'description':  localized(mattr.at('description')!)!
		'demographic':  mattr.get('publicationDemographic')
		'origin':       mattr.get('originalLanguage')
		'status':       mattr.get('status')
		'year':         mattr.get('year')
		'rating':       mattr.get('contentRating')
		'links':        mattr.get('links')
		'tags':         tags
		'artist':       names_of(rel.get('artist'))!
		'author':       names_of(rel.get('author'))!
	})
}

// MangadexCovers is for mangadex manga covers.
struct MangadexCovers {
	Mangadex
}

fn (mut x MangadexCovers) items() ! {
	base := '${x.root}/covers/${x.uuid}/'
	x.api.covers_manga(x.uuid, fn [mut x, base] (cover Value) ! {
		data := x.transform_cover(cover)!
		name := data.at('cover')!.str()
		text.nameext_from_url(name, data)
		data.set('cover_id', data.at('filename')!)
		x.yield_directory(data)!
		x.yield_url(base + name, data)!
	})!
}

fn (mut x MangadexCovers) transform_cover(cover Value) !Value {
	relationships := relationships_of(cover)!
	cattributes := cover.at('attributes')!

	return x.manga_info_of(relationships)!.merge(value.dict({
		'cover':        cattributes.at('fileName')!
		'lang':         cattributes.get('locale')
		'volume':       v(text.parse_int(cattributes.at('volume')!))
		'date':         v(dt.parse_iso(cattributes.at('createdAt')!))
		'date_updated': v(dt.parse_iso(cattributes.at('updatedAt')!))
	}))
}

// MangadexChapter is for manga-chapters from mangadex.org.
struct MangadexChapter {
	Mangadex
}

fn (mut x MangadexChapter) items() ! {
	mut data := chapter_cache.data.pop(x.uuid)
	if data.is_none() {
		chapter := x.api.chapter(x.uuid)!
		data = x.transform(chapter)!
	}

	if data.get('_external_url').truthy() && !data.at('count')!.truthy() {
		return exception.abort('Chapter ${data.at('chapter')!}${data.at('chapter_minor')!} is not ' +
			'available on MangaDex and can instead be read on the ' +
			"official publisher's website at ${data.at('_external_url')!}.")
	}

	x.yield_directory(data)!

	mut path := 'data'
	mut key := 'data'
	if x.config('data-saver', v(false)).truthy() {
		path = 'data-saver'
		key = 'dataSaver'
	}

	server := x.api.athome_server(x.uuid)!
	chapter := server.at('chapter')!
	base := '${server.at('baseUrl')!}/${path}/${chapter.at('hash')!}/'

	reverse := x.config('page-reverse').truthy()
	files := chapter.at(key)!.iter()!
	for i in 0 .. files.len {
		num := if reverse { files.len - i } else { i + 1 }
		file := files[num - 1].str()
		data.set('page', num)
		text.nameext_from_url(file, data)
		x.yield_url(base + file, data)!
	}
}

// MangadexManga is for manga from mangadex.org.
struct MangadexManga {
	Mangadex
}

fn (mut x MangadexManga) items() ! {
	if x.config('covers', v(false)).truthy() {
		x.yield_queue('${x.root}/title/${x.uuid}?tab=art', value.dict({
			'_extractor': v('MangadexCoversExtractor')
		}))!
	}
	items_chapters(mut x)!
}

fn (mut x MangadexManga) chapters(emit Emit) ! {
	x.api.manga_feed(x.uuid, emit)!
}

// MangadexFeed is for chapters from your Updates Feed.
struct MangadexFeed {
	Mangadex
}

fn (mut x MangadexFeed) items() ! {
	items_chapters(mut x)!
}

fn (mut x MangadexFeed) chapters(emit Emit) ! {
	x.api.user_follows_manga_feed(emit)!
}

// MangadexFollowing is for followed manga from your Library.
struct MangadexFollowing {
	Mangadex
}

fn (mut x MangadexFollowing) items() ! {
	items_manga(mut x)!
}

fn (mut x MangadexFollowing) manga(emit Emit) ! {
	x.api.user_follows_manga(emit)!
}

// MangadexList is for mangadex MDLists.
struct MangadexList {
	Mangadex
mut:
	feed bool
}

fn (mut x MangadexList) setup() ! {
	if x.group(1) == 'feed' {
		x.feed = true
		x.set_category(x.cls.category, 'list-feed')
	}
}

fn (mut x MangadexList) items() ! {
	if x.feed {
		items_chapters(mut x)!
	} else {
		items_manga(mut x)!
	}
}

fn (mut x MangadexList) chapters(emit Emit) ! {
	x.api.list_feed(x.uuid, emit)!
}

fn (mut x MangadexList) manga(emit Emit) ! {
	mut items := []Value{}
	for item in x.api.list(x.uuid)!.at('relationships')!.iter()! {
		if item.at('type')! == v('manga') {
			items << item
		}
	}
	for item in items {
		emit(item)!
	}
}

// MangadexAuthor is for mangadex authors.
struct MangadexAuthor {
	Mangadex
}

fn (mut x MangadexAuthor) items() ! {
	x.api.manga_author(x.uuid, fn [mut x] (manga Value) ! {
		manga.set('_extractor', 'MangadexMangaExtractor')
		url := '${x.root}/title/${manga.at('id')!}'
		x.yield_queue(url, manga)!
	})!
}
