// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://kagane.org/
module kagane

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?kagane\.(?:si|cx|moe|net|to|org)'

// site is what the classes have in common.
const site = Class{
	category: 'kagane'
	root:     'https://kagane.si'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'KaganeChapterExtractor'
		category: 'kagane'
		root:     'https://kagane.si'
		pattern:  base_pattern + r'(/series/([\w-]+)/reader/([\w-]+))'
		example:  'https://kagane.si/series/MANGA_ID/reader/CHAPTER_ID'
		new:      fn () Site {
			return &KaganeChapter{}
		}
	},
	Class{
		...site
		name:             'KaganeMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		chapterclass:     'KaganeChapterExtractor'
		reverse:          false
		pattern:          base_pattern + r'/series/([\w-]+)'
		example:          'https://kagane.si/series/MANGA_ID'
		new:              fn () Site {
			return &KaganeManga{}
		}
	},
]

fn integrity(mut x extractor.Extractor) !Value {
	return x.request_json('${x.root}/api/integrity', method: 'POST')!.at('token')!
}

fn cached_manga_info(mut x extractor.Extractor, sid string) !Value {
	return x.cache('kagane._manga_info-${sid}', fn [mut x, sid] () !Value {
		return manga_info(mut x, sid)!
	})!
}

fn manga_info(mut x extractor.Extractor, sid string) !Value {
	data := x.request_json('${x.root}/api/v2/series/${sid}')!

	return value.dict({
		'manga_id':       data.at('series_id')!
		'manga':          data.at('title')!
		'manga_alt':      names(data.at('series_alternate_titles')!, 'title')!
		'type':           data.at('format')!
		'content_rating': data.at('age_rating')!
		'status':         data.at('publication_status')!
		'rating':         data.at('average_rating')!
		'manga_date':     v(dt.parse_iso(data.get('created_at')))
		'genres':         names(data.get('genres').or_(value.new_list()), 'genre_name')!
		'tags':           names(data.get('tags').or_(value.new_list()), 'tag_name')!
		'lang':           v('en')
		'language':       v('English')
	})
}

// names is `[item[key] for item in items]`.
fn names(items Value, key string) !Value {
	res := value.new_list()
	for item in items.iter()! {
		res.push(item.at(key)!)
	}
	return res
}

struct KaganeChapter {
	extractor.GalleryExtractor
}

fn (mut x KaganeChapter) setup() ! {
	x.root = text.root_from_url(x.url)
	x.GalleryExtractor.setup()!
}

fn (mut x KaganeChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x KaganeChapter) metadata(page string) !Value {
	chapter_string := text.unescape(text.extr(page, 'property="og:title" content="', '"'))

	m := re.re(r'\s+-\s+(?:[Vv]olume\s*(\d+)\s*)?[Cc]hapter\s*(\d+)([^\s]*)?(?:\s+-\s+(?:[Cc]h(?:apter|\.) [^\s]+(?:\s+-)?\s*)?(.+))?$').search(chapter_string) or {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'groups'")
	}

	mut base := x.base()
	return cached_manga_info(mut base, value.slice(x.group(1), -36))!.merge(value.dict({
		'chapter_id':     v(x.group(2))
		'title':          v(m.group(4))
		'volume':         v(text.parse_int(m.group(1)))
		'chapter':        v(text.parse_int(m.group(2)))
		'chapter_minor':  v(m.group(3))
		'chapter_string': v(chapter_string)
	}))
}

fn (mut x KaganeChapter) images(_ string, emit Emit) ! {
	cid := value.slice(x.group(2), -36)
	mut base := x.base()
	token := x.cache('kagane._integrity', fn [mut base] () !Value {
		return integrity(mut base)!
	}, exp: 300, mem: false)!
	resp := x.request_json('${x.root}/api/v2/books/${cid}',
		method:  'POST'
		headers: {
			'x-integrity-token': token.str()
		}
	)!

	for data in resp.at('manifest', 'pages')!.iter()! {
		url := '${resp.at('cache_url')!}/api/v2/books/page/${cid}/${data.at('page_id')!}.${data.at('ext')!}?token=${resp.at('access_token')!}'
		emit(extractor.image(url, data))!
	}
}

struct KaganeManga {
	extractor.MangaExtractor
}

fn (mut x KaganeManga) setup() ! {
	x.root = text.root_from_url(x.url)
	x.MangaExtractor.setup()!
}

fn (mut x KaganeManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x KaganeManga) chapters(_ string) ![]Value {
	mut x_ := x.base()
	mid := value.slice(x.group(0), -36)
	manga := cached_manga_info(mut x_, mid)!
	base := '${x.root}/series/${mid}/reader/'

	cinfo := x.request_json('${x.root}/api/v2/series/${mid}/books/index?fields=List')!

	// 0 book_id
	// 1 sort_no
	// 2 chapter_no
	// 3 volume_no
	// 4 group_ix
	// 5 released_at
	// 6 title
	// 7 page_count
	// 8 published_on
	// 9 internal_release

	mut results := []Value{}
	for ch in cinfo.at('books')!.iter()! {
		chapter, sep, minor := text.partition(ch.idx(2)!.as_str('partition')!, '.')
		id := ch.idx(0)!
		results << extractor.chapter(base + id.str(), manga.merge(value.dict({
			'volume':        v(text.parse_int(ch.idx(3)!))
			'chapter':       v(text.parse_int(chapter))
			'chapter_minor': v(sep + minor)
			'chapter_id':    id
			'date':          v(dt.parse_ts(ch.idx(5)!))
		})))
	}
	return results
}
