// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.sex.com/
module sexcom

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.value { DateTime, Emit, Value, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?sex\.com(?:/[a-z]{2})?'

// site is what the classes have in common.
const site = Class{
	category:     'sexcom'
	filename_fmt: '{pin_id}{title:? //}.{extension}'
	archive_fmt:  '{pin_id}'
	root:         'https://www.sex.com'
}

pub const classes = [
	Class{
		...site
		name:        'SexcomPinExtractor'
		subcategory: 'pin'
		pattern:     base_pattern + r'(/(?:\w\w/(?:pic|gif|video)s|pin)/\d+/?)(?!.*#related$)'
		example:     'https://www.sex.com/pin/12345-TITLE/'
		new:         fn () Site {
			return &SexcomPin{}
		}
	},
	Class{
		...site
		name:          'SexcomRelatedPinExtractor'
		subcategory:   'related-pin'
		directory_fmt: ['{category}', 'related {original_pin[pin_id]}']
		pattern:       base_pattern + r'(/pin/(\d+)/?).*#related$'
		example:       'https://www.sex.com/pin/12345#related'
		new:           fn () Site {
			return &SexcomRelatedPin{}
		}
	},
	Class{
		...site
		name:          'SexcomPinsExtractor'
		subcategory:   'pins'
		directory_fmt: ['{category}', '{user}']
		pattern:       base_pattern + '/user/([^/?#]+)/pins/'
		example:       'https://www.sex.com/user/USER/pins/'
		new:           fn () Site {
			return &SexcomPins{}
		}
	},
	Class{
		...site
		name:          'SexcomLikesExtractor'
		subcategory:   'likes'
		directory_fmt: ['{category}', '{user}', 'Likes']
		pattern:       base_pattern + '/user/([^/?#]+)/likes/'
		example:       'https://www.sex.com/user/USER/likes/'
		new:           fn () Site {
			return &SexcomLikes{}
		}
	},
	Class{
		...site
		name:          'SexcomBoardExtractor'
		subcategory:   'board'
		directory_fmt: ['{category}', '{user}', '{board}']
		pattern:       base_pattern + '/user/([^/?#]+)/(?!(?:following|pins|repins|likes)/)([^/?#]+)'
		example:       'https://www.sex.com/user/USER/BOARD/'
		new:           fn () Site {
			return &SexcomBoard{}
		}
	},
	Class{
		...site
		name:          'SexcomFeedExtractor'
		subcategory:   'feed'
		directory_fmt: ['{category}', 'feed']
		pattern:       base_pattern + '/feed'
		example:       'https://www.sex.com/feed/'
		new:           fn () Site {
			return &SexcomFeed{}
		}
	},
	Class{
		...site
		name:          'SexcomSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'search', '{search[search]}']
		pattern:       base_pattern + r'/(?:(pic|gif|video)s(?:\?(search=[^#]+)$|/([^/?#]*))|search/(pic|gif|video)s)/?(?:\?([^#]+))?'
		example:       'https://www.sex.com/search/pics?query=QUERY'
		new:           fn () Site {
			return &SexcomSearch{}
		}
	},
]

// SexcomSite is what SexcomExtractor.items() calls.
interface SexcomSite {
	Site
mut:
	gifs bool
	metadata() !Value
	pins(emit Emit) !
	parse_pin(url string) !Value
}

struct Sexcom {
	extractor.Extractor
mut:
	gifs bool
}

// pin_items is SexcomExtractor.items().
fn pin_items(mut s SexcomSite) ! {
	mut x := s.base()
	s.gifs = x.config('gifs', v(true)).truthy()

	x.yield_directory(s.metadata()!)!
	s.pins(fn [mut x, mut s] (pin_url Value) ! {
		pin := s.parse_pin(pin_url.str())!
		if !pin.truthy() {
			return
		}

		url := pin.at('url')!.str()
		if d := date_from_url(url) {
			pin.set('date_url', d)
			if !pin.has('date') {
				pin.set('date', d)
			}
		}
		tags := new_list()
		for tag in pin.at('tags')!.strings() {
			if tag == '' {
				return value.new_error('IndexError', 'string index out of range')
			}
			tags.push(if tag[0] == `@` { tag[1..] } else { tag })
		}
		pin.set('tags', tags)

		x.yield_url(url, pin)!
	})!
}

// date_from_url is the date that the path of a file has: '.../2014/08/26/7637609.jpg'.
fn date_from_url(url string) ?DateTime {
	parts := text.rsplit(url, '/', 4)
	mut date := []int{}
	for i in 1 .. 4 {
		part := parts[i] or { return none }
		n := v(part).to_int() or { return none }
		date << int(n.int())
	}
	return dt.datetime(date[0], date[1], date[2]) or { return none }
}

fn (mut x Sexcom) metadata() !Value {
	return new_dict()
}

fn (mut x Sexcom) pagination(first string, emit Emit) ! {
	mut url := first
	for {
		mut extr := text.extract_from(x.request(url)!.text())
		url = extr.get('<link rel="next" href="', '"')

		for {
			href := extr.get('<a class="image_wrapper" href="', '"')
			if href == '' {
				break
			}
			emit(v(x.root + href))!
		}

		if url == '' {
			return
		}
		url = text.urljoin(x.root, text.unescape(url))
	}
}

// parse_pin returns None for a pin that cannot be fetched.
fn (mut x Sexcom) parse_pin(pin_url string) !Value {
	mut url := pin_url
	if url.contains('/pin/') {
		if !url.ends_with('/') {
			url += '/'
		}
	} else if url.ends_with('/') {
		url = url[..url.len - 1]
	}

	mut response := x.request(url, fatal: .no, allow_redirects: false)!
	mut location := response.headers.get_or('location', '')

	if location != '' {
		if location[0] == `/` {
			location = x.root + location
		}
		if location.len <= 25 {
			x.log.warning('Unable to fetch ${url}: Redirect to homepage')
			return value.none_
		}
		response = x.request(location, fatal: .no)!
	}

	if response.status >= 400 {
		x.log.warning('Unable to fetch ${url}: ${response.status} ${response.reason}')
		return value.none_
	}

	if response.url.contains('/pin/') {
		return x.parse_pin_legacy(response)!
	}
	if response.url.contains('/videos/') {
		return x.parse_pin_video(response)!
	}
	return x.parse_pin_image(response)!
}

fn (mut x Sexcom) parse_pin_legacy(response &http.Response) !Value {
	mut extr := text.extract_from(response.text())
	data := new_dict()

	data.set('_http_headers', v({
		'Referer': response.url
	}))
	data.set('thumbnail', extr.get('itemprop="thumbnail" content="', '"'))
	type_ := text.lower(text.strip(extr.get('<h1>', '<').trim_right(' -')))
	data.set('type', type_)
	data.set('title', text.unescape(extr.get('itemprop="name">', '<')))
	data.set('repins', text.parse_int(text.extr(extr.get('"btn-group"', '</div>'),
		'"btn btn-primary">', '<')))
	data.set('likes', text.parse_int(text.extr(extr.get('"btn-group"', '</div>'),
		'"btn btn-default">', '<')))
	data.set('pin_id', text.parse_int(extr.get('data-id="', '"')))

	if type_ == 'video' {
		info := extr.get('player.updateSrc(', ');')

		if info != '' {
			path := if pos := info.index("label: 'HD'") {
				text.rextr(info, "src: '", "'", pos: pos)
			} else {
				text.extr(info, "src: '", "'")
			}
			text.nameext_from_url(path, data)
			data.set('url', path)
		} else {
			iframe := extr.get('<iframe', '>')
			mut src := text.extr(iframe, ' src="', '"')
			if src == '' {
				src = text.extr(iframe, " src='", "'")
			}
			if src == '' {
				x.log.warning('Unable to fetch media from ${response.url}')
				return value.none_
			}
			data.set('extension', value.none_)
			data.set('url', 'ytdl:' + src)
		}
	} else {
		data.set('_http_validate', value.func('_check_empty', fn (args []Value) !Value {
			return v(check_empty(args[0])!)
		}))
		url := text.unescape(extr.get(' src="', '"'))
		file_url, _, _ := text.partition(url, '?')
		data.set('url', file_url)
		data.set('_fallback', [url])
		text.nameext_from_url(file_url, data)
	}

	data.set('uploader', extr.get('itemprop="author">', '<'))
	data.set('date', dt.parse_iso(extr.get('datetime="', '"')))
	data.set('tags', text.split_html(extr.get('class="tags"> Tags', '</div>')))
	data.set('comments', text.parse_int(extr.get('Comments (', ')')))

	return data
}

fn (mut x Sexcom) parse_pin_image(response &http.Response) !Value {
	mut extr := text.extract_from(response.text())
	href, _, _ := text.partition(extr.get(' href="', '"'), '?')
	title, _, type_ := text.rpartition(extr.get('<title>', ' | '), ' ')
	_, _, pin_id := text.rpartition(extr.get('rel="canonical" href="', '"'), '/')
	tags := text.split_html(extr.get('</h1>', '</section>'))

	data := value.dict({
		'_http_headers': v({
			'Referer': response.url
		})
		'url':           v(href)
		'title':         v(text.unescape(title))
		'pin_id':        v(text.parse_int(pin_id))
		'tags':          v(tags)
	})

	text.nameext_from_url(href, data)
	if text.lower(type_) == 'pic' {
		data.set('type', 'picture')
	} else {
		data.set('type', 'gif')
		if x.gifs && data.at('extension')! == v('webp') {
			data.set('extension', 'gif')
			// V bug: https://github.com/vlang/v/issues/35907 (`[href]`)
			data.set('_fallback', []string{len: 1, init: href})
			data.set('url', value.slice(href, 0, -4) + 'gif')
		}
	}

	return data
}

fn (mut x Sexcom) parse_pin_video(response &http.Response) !Value {
	mut extr := text.extract_from(response.text())

	if x.cookies.get('CloudFront-Key-Pair-Id', '.sex.com') == none {
		x.log.warning('CloudFront cookies required for video downloads')
	}

	title := extr.get('<title>', ' | Sex.com<')
	_, _, pin_id := text.rpartition(extr.get('rel="canonical" href="', '"'), '/')
	_, _, tags := text.partition(extr.get('event_name="video_tags_click"', '<div data-testid='),
		'>')
	source := extr.get('<source src="', '"')

	return value.dict({
		'_ytdl_manifest':         v('hls')
		'_ytdl_manifest_headers': v({
			'Referer': response.url
		})
		'extension':              v('mp4')
		'type':                   v('video')
		'title':                  v(text.unescape(title))
		'pin_id':                 v(text.parse_int(pin_id))
		'tags':                   v(text.split_html(tags))
		'url':                    v('ytdl:' + source)
	})
}

// SexcomPin is for a pinned image or video on www.sex.com.
struct SexcomPin {
	Sexcom
}

fn (mut x SexcomPin) items() ! {
	pin_items(mut x)!
}

fn (mut x SexcomPin) pins(emit Emit) ! {
	emit(v(x.root + x.group(0)))!
}

// SexcomRelatedPin is for related pins on www.sex.com.
struct SexcomRelatedPin {
	Sexcom
}

fn (mut x SexcomRelatedPin) items() ! {
	pin_items(mut x)!
}

fn (mut x SexcomRelatedPin) metadata() !Value {
	pin := x.parse_pin(x.root + x.group(0))!
	return value.dict({
		'original_pin': pin
	})
}

fn (mut x SexcomRelatedPin) pins(emit Emit) ! {
	url := '${x.root}/pin/related?pinId=${x.group(1)}&limit=24&offset=0'
	x.pagination(url, emit)!
}

// SexcomPins is for a user's pins on www.sex.com.
struct SexcomPins {
	Sexcom
}

fn (mut x SexcomPins) items() ! {
	pin_items(mut x)!
}

fn (mut x SexcomPins) metadata() !Value {
	return v({
		'user': text.unquote(x.group(0))
	})
}

fn (mut x SexcomPins) pins(emit Emit) ! {
	url := '${x.root}/user/${x.group(0)}/pins/'
	x.pagination(url, emit)!
}

// SexcomLikes is for a user's liked pins on www.sex.com.
struct SexcomLikes {
	Sexcom
}

fn (mut x SexcomLikes) items() ! {
	pin_items(mut x)!
}

fn (mut x SexcomLikes) metadata() !Value {
	return v({
		'user': text.unquote(x.group(0))
	})
}

fn (mut x SexcomLikes) pins(emit Emit) ! {
	url := '${x.root}/user/${x.group(0)}/likes/'
	x.pagination(url, emit)!
}

// SexcomBoard is for pins from a board on www.sex.com.
struct SexcomBoard {
	Sexcom
}

fn (mut x SexcomBoard) items() ! {
	pin_items(mut x)!
}

fn (mut x SexcomBoard) metadata() !Value {
	return v({
		'user':  text.unquote(x.group(0))
		'board': text.unquote(x.group(1))
	})
}

fn (mut x SexcomBoard) pins(emit Emit) ! {
	url := '${x.root}/user/${x.group(0)}/${x.group(1)}/'
	x.pagination(url, emit)!
}

// SexcomFeed is for pins from your account's main feed on www.sex.com.
struct SexcomFeed {
	Sexcom
}

fn (mut x SexcomFeed) items() ! {
	pin_items(mut x)!
}

fn (mut x SexcomFeed) metadata() !Value {
	return value.dict({
		'feed': v(true)
	})
}

fn (mut x SexcomFeed) pins(emit Emit) ! {
	if !x.cookies_check(['sess_sex']) {
		x.log.warning("no 'sess_sex' cookie set")
	}
	url := x.root + '/feed/'
	x.pagination(url, emit)!
}

// SexcomSearch is for search results on www.sex.com.
struct SexcomSearch {
	Sexcom
mut:
	params Value
	type_  string
}

fn (mut x SexcomSearch) init() ! {
	t1, qs1, search_alt, t2, qs2 := x.group(0), x.group(1), x.group(2), x.group(3), x.group(4)

	params := text.parse_query(if qs1 != '' { qs1 } else { qs2 })
	x.params = params
	if params.has('query') {
		params.set('search', params.pop('query'))
	}
	params.setdefault('sexual-orientation', 'straight')
	params.setdefault('order', 'likeCount')
	params.setdefault('search', search_alt)

	x.type_ = if t1 != '' { t1 } else { t2 }
	search := params.copy()
	search.set('type', x.type_)
	x.kwdict.set('search', search)
}

fn (mut x SexcomSearch) items() ! {
	root := 'https://imagex1.sx.cdn.live'
	type_ := x.type_
	gifs := x.config('gifs', v(true)).truthy()

	url := '${x.root}/portal/api/${if type_ == 'pic' { 'picture' } else { type_ }}s/search'
	params := x.params
	mut page := text.parse_int(params.get('page'), 1)
	params.set('page', page)
	params.set('limit', 40)

	for {
		data := x.request_json(url, params: params)!

		for pin in data.at('data')!.iter()! {
			mut path := pin.at('uri')!.to_str()!
			pin.set('pin_id', pin.at('id')!)
			pin.delete('id')
			text.nameext_from_url(path, pin)

			if d := date_from_url(path) {
				pin.set('date', d)
				pin.set('date_url', d)
			}

			if type_ == 'pic' {
				pin.set('type', 'picture')
			} else {
				pin.set('type', 'gif')
				if gifs && pin.at('extension')! == v('webp') {
					pin.set('extension', 'gif')
					pin.set('_fallback', [root + path])
					path = value.slice(path, 0, -4) + 'gif'
				}
			}

			pin.set('url', root + path)
			x.yield_directory(pin)!
			x.yield_url(root + path, pin)!
		}

		if v(page).compare(data.at('paging', 'numberOfPages')!)! >= 0 {
			break
		}
		page++
		params.set('page', page)
	}
}

fn check_empty(response Value) !bool {
	return response.at('headers')!.get('content-length') != v('0')
}
