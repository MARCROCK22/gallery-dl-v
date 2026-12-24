// Copyright 2023-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Chevereto galleries
module chevereto

import gallery_dl.dt
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const family = extractor.new_family('chevereto', [
	Instance{
		category: 'jpgfish'
		root:     'https://jpg7.cr'
		pattern:  r'(?:www\.)?jpe?g\d?\.(?:cr|su|pet|fish(?:ing)?|church)'
	},
	Instance{
		category: 'imglike'
		root:     'https://imglike.com'
		pattern:  r'(?:www\.)?imglike\.com'
	},
	Instance{
		category: 'putmega'
		root:     'https://putmega.com'
		pattern:  r'(?:www\.)?putme(?:ga\.com|\.ga)'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:  'chevereto'
	parent:        true
	directory_fmt: ['{category}', '{user}', '{album}']
	archive_fmt:   '{id}'
	family:        family
}

pub const classes = [
	Class{
		...site
		name:        'CheveretoFileExtractor'
		subcategory: 'file'
		pattern:     '(/(?:im(?:g|age)|video|i)/[^/?#]+)'
		example:     'https://jpg7.cr/img/TITLE.ID'
		new:         fn () Site {
			return &CheveretoFile{}
		}
	},
	Class{
		...site
		name:        'CheveretoAlbumExtractor'
		subcategory: 'album'
		pattern:     '(/a(?:lbum)?/[^/?#]+(?:/sub)?)'
		example:     'https://jpg7.cr/album/TITLE.ID'
		new:         fn () Site {
			return &CheveretoAlbum{}
		}
	},
	Class{
		...site
		name:        'CheveretoCategoryExtractor'
		subcategory: 'category'
		pattern:     '(/category/[^/?#]+)'
		example:     'https://imglike.com/category/TITLE'
		new:         fn () Site {
			return &CheveretoCategory{}
		}
	},
	Class{
		...site
		name:        'CheveretoUserExtractor'
		subcategory: 'user'
		pattern:     '(/[^/?#]+(?:/albums)?)'
		example:     'https://jpg7.cr/USER'
		new:         fn () Site {
			return &CheveretoUser{}
		}
	},
]

// State is what upstream keeps in the class CheveretoExtractor.
@[heap]
struct State {
mut:
	password_last string
}

const state_ = &State{}

fn state() &State {
	return unsafe { state_ }
}

struct Chevereto {
	extractor.Extractor
mut:
	path             string
	password_sources ?[]string
}

fn (mut x Chevereto) init() ! {
	x.path = x.group(-1)
}

fn no_callback(page string) ! {}

fn (mut x Chevereto) pagination(first string, callback fn (page string) !, emit Emit) ! {
	mut url := first
	mut page := x.request(url)!.text()

	if page.len_utf8() < 45_000 && page.contains('assword required') {
		form := text.extr(page, '<form ', '</form')
		if form != '' {
			submitted := x.password_submit(url, form)!
			if submitted != '' {
				page = submitted
			}
		}
	}

	callback(page)!

	for {
		for item in text.extract_iter(page, '<div class="list-item-image ', 'image-container') {
			emit(v(text.urljoin(x.root, text.extr(item, '<a href="', '"'))))!
		}

		url = text.extr(page, 'data-pagination="next" href="', '"')
		if url == '' {
			return
		}
		url = text.unescape(url).replace('+', ' ')
		if url[0] == `/` {
			url = x.root + url
		}
		page = x.request(url)!.text()
	}
}

// password_submit returns the page after a password, or '' without one.
fn (mut x Chevereto) password_submit(url string, first string) !string {
	mut last := state()
	mut sources := x.password_sources or {
		mut list := []string{}
		if last.password_last != '' {
			list << last.password_last
		}
		pw := x.config('password')
		if pw.is_str() {
			if pw.s != '' {
				list << pw.s.split(',')
			}
		} else if pw.truthy() {
			list << pw.strings()
		}
		list.reverse_in_place()
		x.password_sources = list.clone()
		list
	}.clone()

	mut form := first
	mut page := ''
	mut tried := []string{}
	for {
		pw := if sources.len > 0 { sources.pop() } else { x.input('Password: ')! }
		if pw == '' {
			break
		}
		if pw in tried {
			continue
		}
		x.log.debug("Submitting password '${pw}'")
		page = x.request(url,
			method: 'POST'
			data:   v({
				'auth_token':       text.unescape(text.extr(form, 'name="auth_token" value="',
					'"'))
				'content-password': pw
			})
		)!.text()
		form = text.extr(page, '<form ', '</form')
		if form == '' {
			last.password_last = pw
			break
		}
		tried << pw
	}
	return page
}

struct CheveretoFile {
	Chevereto
}

fn (mut x CheveretoFile) items() ! {
	page := x.request(x.root + x.path)!.text()
	mut extr := text.extract_from(page)

	typ := text.extr(page, 'property="og:type" content="', '"')
	title := extr.get('property="og:title" content="', '"')

	// V bug: https://github.com/vlang/v/issues/35898 (`Value{}`)
	mut file := value.none_
	mut album_url := ''
	if typ == 'video' {
		file = value.dict({
			'id':        v(x.path.all_after_last('.'))
			'type':      v('video')
			'title':     v(text.unescape(extr.get('property="og:title" content="', '"')))
			'thumbnail': v(extr.get('property="og:image" content="', '"'))
			'url':       v(extr.get('property="og:video" content="', '"'))
			'width':     v(text.parse_int(extr.get('property="video:width" content="', '"')))
			'height':    v(text.parse_int(extr.get('property="video:height" content="', '"')))
			'duration':  v(extr.get('class="far fa-clock"></i>', '—'))
			'album':     v(extr.get('Added to <a', '</a>'))
			'date':      v(dt.parse_iso(extr.get('<span title="', '"')))
			'user':      v(extr.get('username: "', '"'))
		})

		mut album_name := ''
		album_url, _, album_name = text.rpartition(file.get('album').str(), '>')
		file.set('album', text.remove_html(album_name))

		min, _, sec := text.partition(file.get('duration').str(), ':')
		if duration := seconds(min, sec) {
			file.set('duration', duration)
		}
	} else {
		mut url := extr.get('<meta property="og:image" content="', '"')
		if url == '' {
			url = extr.get('url: "', '"')
		}
		if url == '' || url.ends_with('/loading.svg') {
			pos := page.index(' download=') or { -1 }
			url = text.rextr(page, 'href="', '"', pos: pos)
			if !url.starts_with('https://') {
				url = util.decrypt_xor(url, 'seltilovessimpcity@simpcityhatesscrapers'.bytes(),
					fromhex: true
				)!
			}
		}

		mut album_name := ''
		album_url, _, album_name = text.rpartition(extr.get('Added to <a', '</a>'), '>')
		file = value.dict({
			'id':    v(x.path.all_after_last('/').all_after_last('.'))
			'url':   v(url)
			'type':  v(typ)
			'title': v(text.unescape(title))
			'album': v(text.remove_html(album_name))
			'date':  v(dt.parse_iso(extr.get('<span title="', '"')))
			'user':  v(extr.get('username: "', '"'))
		})
	}
	album_slug, _, album_id := text.rpartition(text.rextr(album_url, '/', '"'), '.')
	file.set('album_slug', album_slug)
	file.set('album_id', album_id)

	url := file.get('url').str()
	text.nameext_from_url(url, file)
	x.yield_directory(file)!
	x.yield_url(url, file)!
}

fn seconds(min string, sec string) !i64 {
	return v(min).to_int()!.int() * 60 + v(sec).to_int()!.int()
}

struct CheveretoAlbum {
	Chevereto
mut:
	num int
}

fn (mut x CheveretoAlbum) items() ! {
	url := x.root + x.path
	data := v({
		'_extractor': 'CheveretoFileExtractor'
	})

	if x.path.ends_with('/sub') {
		x.pagination(url, no_callback, fn [mut x, data] (album Value) ! {
			x.album_items(album.str(), data)!
		})!
	} else {
		x.album_items(url, data)!
	}
}

fn (mut x CheveretoAlbum) album_items(album string, data Value) ! {
	x.num = 0
	x.pagination(album, fn [mut x] (page string) ! {
		x.extract_metadata_album(page)!
	}, fn [mut x, data] (item_url Value) ! {
		x.num++
		num := x.num
		x.kwdict.set('num', num)
		x.yield_queue(item_url.str(), data)!
	})!
}

fn (mut x CheveretoAlbum) extract_metadata_album(page string) ! {
	url, url_end := text.extract(page, 'property="og:url" content="', '"')
	title, pos := text.extract(page, 'property="og:title" content="', '"', url_end)
	if url_end == 0 {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'rfind'")
	}

	kwdict := x.kwdict
	album_slug, _, album_id := text.rpartition(url.all_after_last('/'), '.')
	kwdict.set('album_slug', album_slug)
	kwdict.set('album_id', album_id)
	if pos == url_end {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}
	kwdict.set('album', text.unescape(title))
	count, _ := text.extract(page, 'data-text="image-count">', '<', pos)
	kwdict.set('count', text.parse_int(count))
}

struct CheveretoCategory {
	Chevereto
}

fn (mut x CheveretoCategory) items() ! {
	data := v({
		'_extractor': 'CheveretoFileExtractor'
	})
	x.pagination(x.root + x.path, no_callback, fn [mut x, data] (image Value) ! {
		x.yield_queue(image.str(), data)!
	})!
}

struct CheveretoUser {
	Chevereto
}

fn (mut x CheveretoUser) items() ! {
	data_file := v({
		'_extractor': 'CheveretoFileExtractor'
	})
	data_album := v({
		'_extractor': 'CheveretoAlbumExtractor'
	})
	x.pagination(x.root + x.path, no_callback, fn [mut x, data_file, data_album] (item Value) ! {
		url := item.str()
		data := if url.contains('/album/') || url.contains('/a/') { data_album } else { data_file }
		x.yield_queue(url, data)!
	})!
}
