// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://comick.io/
module comick

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?comick\.io'

// site is what the classes have in common.
const site = Class{
	category: 'comick'
	root:     'https://comick.io'
}

pub const classes = [
	Class{
		...site
		name:          'ComickCoversExtractor'
		subcategory:   'covers'
		directory_fmt: ['{category}', '{manga}', 'Covers']
		filename_fmt:  '{volume:>02}_{lang}.{extension}'
		archive_fmt:   'c_{id}'
		pattern:       base_pattern + r'/comic/([\w-]+)/cover'
		example:       'https://comick.io/comic/MANGA/cover'
		new:           fn () Site {
			return &ComickCovers{}
		}
	},
	Class{
		...extractor.chapter_class
		name:        'ComickChapterExtractor'
		category:    'comick'
		archive_fmt: '{chapter_hid}_{page}'
		root:        'https://comick.io'
		pattern:     base_pattern + r'/comic/([\w-]+)/(\w+(?:-(?:chapter|volume)-[^/?#]+)?)'
		example:     'https://comick.io/comic/MANGA/ID-chapter-123-en'
		new:         fn () Site {
			return &ComickChapter{}
		}
	},
	Class{
		...site
		name:             'ComickMangaExtractor'
		subcategory:      'manga'
		categorytransfer: true
		pattern:          base_pattern + r'/comic/([\w-]+)/?(?:\?([^#]+))?'
		example:          'https://comick.io/comic/MANGA'
		new:              fn () Site {
			return &ComickManga{}
		}
	},
]

fn manga_key(slug string) string {
	return 'comick._manga_info-${slug}'
}

// cached_manga is `self.cache(self._manga_info, slug)`.
fn cached_manga(mut x extractor.Extractor, slug string) !Value {
	return x.cache(manga_key(slug), fn [mut x, slug] () !Value {
		return manga_info(mut x, slug)!
	})!
}

fn manga_info(mut x extractor.Extractor, slug string) !Value {
	url := '${x.root}/comic/${slug}'
	page := x.request(url)!.text()
	data := x.extract_nextdata(page)!
	props := data.at('props', 'pageProps')!
	comic := props.at('comic')!

	genre := new_list()
	theme := new_list()
	mut format := v('')
	for entry in comic.at('md_comic_md_genres')!.iter()! {
		item := entry.at('md_genres')!
		group := item.at('group')!
		if group == v('Genre') {
			genre.push(item.at('name')!)
		} else if group == v('Theme') {
			theme.push(item.at('name')!)
		} else {
			format = item.at('name')!
		}
	}

	mut tags := value.tuple([])
	mut publisher := value.tuple([])
	mu := comic.at('mu_comics')!
	if mu.truthy() {
		tags = pluck(mu.at('mu_comic_categories')!, 'mu_categories', 'title')!
		publisher = pluck(mu.at('mu_comic_publishers')!, 'mu_publishers', 'title')!
	}

	return value.dict({
		'manga':        comic.at('title')!
		'manga_id':     comic.at('id')!
		'manga_hid':    comic.at('hid')!
		'manga_slug':   comic.at('slug')!
		'manga_titles': pluck(comic.at('md_titles')!, 'title')!
		'artist':       pluck(props.at('artists')!, 'name')!
		'author':       pluck(props.at('authors')!, 'name')!
		'genre':        genre
		'theme':        theme
		'format':       format
		'tags':         tags
		'publisher':    publisher
		'published':    v(text.parse_int(comic.at('year')!))
		'description':  comic.at('desc')!
		'demographic':  props.at('demographic')!
		'origin':       comic.at('iso639_1')!
		'mature':       props.at('matureContent')!
		'rating':       comic.at('content_rating')!
		'rank':         comic.at('follow_rank')!
		'score':        v(text.parse_float(comic.at('bayesian_rating')!))
		'status':       v(if comic.at('status')! == v(2) { 'Complete' } else { 'Ongoing' })
		'links':        comic.at('links')!
		'_build_id':    data.at('buildId')!
	})
}

// pluck is `[e[key] for e in list]`.
fn pluck(list Value, keys ...string) !Value {
	res := new_list()
	for e in list.iter()! {
		res.push(e.at(...keys)!)
	}
	return res
}

struct ComickCovers {
	extractor.GalleryExtractor
mut:
	slug string
}

fn (mut x ComickCovers) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x ComickCovers) metadata(page string) !Value {
	mut base := x.base()
	manga := cached_manga(mut base, x.group(0))!
	x.slug = manga.at('manga_slug')!.str()
	return manga
}

fn (mut x ComickCovers) images(_ string, emit Emit) ! {
	url := '${x.root}/comic/${x.slug}/cover'
	page := x.request(url)!.text()
	data := x.extract_nextdata(page)!

	covers := data.at('props', 'pageProps', 'comic', 'md_covers')!
	covers.reverse()

	for cover in covers.arr() {
		emit(extractor.image('https://meo.comick.pictures/' + cover.at('b2key')!.to_str()!, value.dict({
			'id':     cover.at('id')!
			'width':  cover.at('w')!
			'height': cover.at('h')!
			'size':   cover.at('s')!
			'lang':   cover.at('locale')!
			'volume': v(text.parse_int(cover.at('vol')!))
			'cover':  cover
		})))!
	}
}

struct ComickChapter {
	extractor.GalleryExtractor
mut:
	pages Value
}

fn (mut x ComickChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x ComickChapter) chapter_info(manga Value, chstr string) !Value {
	slug := manga.at('manga_slug')!
	url := '${x.root}/_next/data/${manga.at('_build_id')!}/comic/${slug}/${chstr}.json'
	params := value.dict({
		'slug':    slug
		'chapter': v(chstr)
	})
	return x.request_json(url, params: params)!.at('pageProps')!
}

// chapter_props is upstream's `self._chapter_info(self, manga, chstr)`. That is one `self` too many:
// every chapter ends with this error. With chapter_info() instead, it would work.
fn (mut x ComickChapter) chapter_props(manga Value, chstr string) !Value {
	return value.new_error('TypeError',
		'ComickBase._chapter_info() takes 3 positional arguments but 4 were given')
}

fn (mut x ComickChapter) metadata(page string) !Value {
	mut base := x.base()
	mut slug, mut chstr := x.group(0), x.group(1)
	mut manga := cached_manga(mut base, slug)!

	mut props := value.none_
	mut retry_buildid := false
	for {
		props = x.chapter_props(manga, chstr) or {
			exc := exception.get(err) or { return err }
			if !exc.kind.is_a(.http) {
				return err
			}
			if isnil(exc.response) {
				return value.new_error('AttributeError',
					"'NoneType' object has no attribute 'status_code'")
			}
			if exc.response.status != 404 {
				return err
			}
			if exc.response.headers.get_or('Content-Type', '').starts_with('text/html') {
				if retry_buildid {
					return err
				}
				x.log.debug('Updating Next.js build ID')
				retry_buildid = true
				x.cache_update(manga_key(slug), value.none_)
				manga = cached_manga(mut base, slug)!
				continue
			}
			if exc.response.content()!.bytestr().contains('"notFound":true') {
				return exception.not_found('chapter')
			}
			return err
		}

		if props.has('__N_REDIRECT') {
			path := props.at('__N_REDIRECT')!.as_str('rsplit')!
			x.log.debug('Following redirect to ${path}')
			parts := text.rsplit(path, '/', 2)
			if parts.len < 3 {
				return value.new_error('ValueError', 'not enough values to unpack (expected 3, got ${parts.len})')
			}
			slug, chstr = parts[1], parts[2]
			continue
		}

		break
	}
	ch := props.at('chapter')!

	x.pages = ch.at('md_images')!

	mut chapter, mut sep, mut minor := '', '', ''
	chap := ch.at('chap')!
	if chap.truthy() {
		chapter, sep, minor = text.partition(chap.as_str('partition')!, '.')
	}

	return manga.merge(value.dict({
		'title':          props.at('chapTitle')!
		'volume':         v(text.parse_int(ch.at('vol')!))
		'chapter':        v(text.parse_int(chapter))
		'chapter_minor':  v(sep + minor)
		'chapter_id':     ch.at('id')!
		'chapter_hid':    ch.at('hid')!
		'chapter_string': v(chstr)
		'group':          ch.at('group_name')!
		'date':           v(dt.parse_iso(value.slice(ch.at('created_at')!.to_str()!, 0, 19)))
		'date_updated':   v(dt.parse_iso(value.slice(ch.at('updated_at')!.to_str()!, 0, 19)))
		'lang':           ch.at('lang')!
	}))
}

fn (mut x ComickChapter) images(page string, emit Emit) ! {
	if !x.pages.idx(0)!.get('b2key').truthy() && x.pages.arr().all(!it.get('b2key').truthy()) {
		x.log.error("${x.group(1)}: Broken Chapter (missing 'b2key' for all pages)")
		return
	}

	for img in x.pages.arr() {
		emit(extractor.image('https://meo.comick.pictures/' + img.at('b2key')!.to_str()!, value.dict({
			'width':     img.at('w')!
			'height':    img.at('h')!
			'size':      img.at('s')!
			'optimized': img.at('optimized')!
		})))!
	}
}

struct ComickManga {
	extractor.MangaExtractor
}

fn (mut x ComickManga) items() ! {
	mut base := x.base()
	manga := cached_manga(mut base, x.group(0))!
	slug := manga.at('manga_slug')!.str()
	x.cache_update(manga_key(slug), manga)

	x.chapters(manga, fn [mut x, manga, slug] (ch Value) ! {
		ch.update(manga)
		ch.set('_extractor', 'ComickChapterExtractor')

		chap := ch.at('chap')!
		volume := if chap.truthy() { value.none_ } else { ch.at('vol')! }
		mut url := '${x.root}/comic/${slug}/${ch.at('hid')!}'
		if chap.truthy() {
			url += '-chapter-${chap}-${ch.at('lang')!}'
			chapter, sep, minor := text.partition(chap.as_str('partition')!, '.')
			ch.set('volume', text.parse_int(ch.at('vol')!))
			ch.set('chapter', text.parse_int(chapter))
			ch.set('chapter_minor', sep + minor)
		} else if volume.truthy() {
			url += '-volume-${volume}-${ch.at('lang')!}'
			ch.set('volume', text.parse_int(volume))
			ch.set('chapter', 0)
			ch.set('chapter_minor', '')
		} else {
			ch.set('volume', 0)
			ch.set('chapter', 0)
			ch.set('chapter_minor', '')
		}

		x.yield_queue(url, ch)!
	})!
}

fn (mut x ComickManga) chapters(manga Value, emit Emit) ! {
	mut info := true

	url := 'https://api.comick.io/comic/${manga.at('manga_hid')!}/chapters'
	headers := {
		'Origin':         'https://comick.io'
		'Sec-Fetch-Dest': 'empty'
		'Sec-Fetch-Mode': 'cors'
		'Sec-Fetch-Site': 'same-site'
	}

	query := text.parse_query_list(x.group(1), ['lang'])

	mut lang := query.get('lang').or_(x.config('lang'))
	if !lang.truthy() {
		lang = value.none_
	} else if !lang.is_str() {
		lang = v(lang.iter()!.map(it.str()).join(','))
	}

	mut page := text.parse_int(query.get('page'), 1)
	params := value.dict({
		'lang': lang
		'page': v(page)
	})

	date_order := query.get('date-order')
	chap_order := query.get('chap-order')
	if date_order.truthy() {
		params.set('date-order', date_order)
	} else if chap_order.truthy() {
		params.set('chap-order', chap_order)
	} else {
		params.set('chap-order', if x.config('chapter-reverse', v(false)).truthy() {
			'0'
		} else {
			'1'
		})
	}

	mut group := query.get('group')
	if group == v('0') {
		group = value.none_
	}

	for {
		data := x.request_json(url, params: params, headers: headers)!
		limit := data.at('limit')!.int()

		if info {
			info = false
			total := data.at('total')!.int() - limit * page
			if total > limit {
				x.log.info('Collecting ${total} chapters')
			}
		}

		for ch in data.at('chapters')!.iter()! {
			if !group.is_none() {
				groups := ch.at('group_name')!
				if !groups.truthy() || !groups.contains(group) {
					continue
				}
			}
			emit(ch)!
		}

		if data.at('total')!.int() <= limit * page {
			return
		}
		page++
		params.set('page', page)
	}
}
