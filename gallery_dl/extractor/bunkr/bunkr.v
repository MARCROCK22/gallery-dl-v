// Copyright 2022-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://bunkr.cr/
module bunkr

import gallery_dl.config
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.extractor.lolisafe { Files }
import gallery_dl.http
import gallery_dl.random
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, new_list, v }

const base_pattern = r'(?:bunkr:(?:https?://)?([^/?#]+)|(?:https?://)?(?:app\.)?(bunkr+\.(?:s[kiux]|c[irx]|fi|p[hks]|ru|l[av]|is|to|a[cx]|by|black|cat|media|red|site|ws|org)))'

// site is what the classes have in common.
const site = Class{
	category:     'bunkr'
	basecategory: 'lolisafe'
	archive_fmt:  '{album_id}_{id|id_url|slug}'
	root:         'https://bunkr.cr'
}

pub const classes = [
	Class{
		...site
		name:          'BunkrAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album_name} ({album_id})']
		pattern:       base_pattern + '/a/([^/?#]+)'
		pattern_fn:    fn () string {
			return tlds_pattern('/a/([^/?#]+)')
		}
		example:       'https://bunkr.cr/a/ID'
		new:           fn () Site {
			return &BunkrAlbum{}
		}
	},
	Class{
		...site
		name:        'BunkrMediaExtractor'
		subcategory: 'media'
		pattern:     base_pattern + '(/[fvid]/[^/?#]+)'
		pattern_fn:  fn () string {
			return tlds_pattern('(/[fvid]/[^/?#]+)')
		}
		example:     'https://bunkr.cr/f/FILENAME'
		new:         fn () Site {
			return &BunkrMedia{}
		}
	},
	Class{
		...site
		name:        'BunkrDirectLinkExtractor'
		subcategory: 'direct-link'
		pattern:     r'https://cdn\d*\.bunkr\.ru()()(/.+)'
		example:     'https://cdn123.bunkr.ru/NAME-ID.EXT'
		new:         fn () Site {
			return &BunkrDirectLink{}
		}
	},
]

const root_api = 'https://dl.bunkr.cr'
const root_sign = 'https://glb-apisign.cdn.cr'

// tlds_pattern is the pattern of a class: with the 'tlds' option, it accepts all top-level domains.
fn tlds_pattern(path string) string {
	if config.get(['extractor', 'bunkr'], 'tlds').truthy() {
		return r'(?:bunkr:(?:https?://)?([^/?#]+)|(?:https?://)?(?:app\.)?(bunkr+\.\w+))' + path
	}
	return base_pattern + path
}

const legacy_domains = [
	'bunkr.ax',
	'bunkr.cat',
	'bunkr.ru',
	'bunkrr.ru',
	'bunkr.su',
	'bunkrr.su',
	'bunkr.la',
	'bunkr.is',
	'bunkr.to',
]

// State is what upstream keeps in the module.
@[heap]
struct State {
mut:
	domains    []string
	cf_domains []string
}

const state_ = &State{
	domains: [
		'bunkr.ac',
		'bunkr.by',
		'bunkr.ci',
		'bunkr.cr',
		'bunkr.cx',
		'bunkr.fi',
		'bunkr.lv',
		'bunkr.ph',
		'bunkr.pk',
		'bunkr.ps',
		'bunkr.si',
		'bunkr.sk',
		'bunkr.sx',
		'bunkr.ws',
		'bunkr.black',
		'bunkr.red',
		'bunkr.media',
		'bunkr.site',
	]
}

fn state() &State {
	return unsafe { state_ }
}

struct BunkrAlbum {
	lolisafe.LolisafeAlbum
mut:
	endpoint string
	offset   int
}

fn (mut x BunkrAlbum) setup() ! {
	x.LolisafeAlbum.setup()!
	domain := if x.group(0) != '' {
		x.group(0)
	} else if x.group(1) != '' {
		x.group(1)
	} else {
		'bunkr.cr'
	}
	if domain !in legacy_domains {
		x.root = 'https://' + domain
	}
}

fn (mut x BunkrAlbum) init() ! {
	x.LolisafeAlbum.init()!

	endpoint := x.config('endpoint')
	x.endpoint = if !endpoint.truthy() {
		root_api + '/api/_001_v2'
	} else if endpoint.str().starts_with('/') {
		root_api + endpoint.str()
	} else {
		endpoint.str()
	}

	x.offset = 0
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		return x.follow_request(url, a)!
	}
}

fn (mut x BunkrAlbum) items() ! {
	lolisafe.items(mut x)!
}

fn (mut x BunkrAlbum) skip_files(num int) !int {
	x.offset = num
	return num
}

// follow_request is request() of upstream's class. It follows redirects itself, to go to another
// domain when one has a Cloudflare challenge.
fn (mut x BunkrAlbum) follow_request(first string, a RequestArgs) !&http.Response {
	args := RequestArgs{
		...a
		encoding:        'utf-8'
		allow_redirects: false
	}
	mut s := state()
	mut url := first

	for {
		mut path := ''
		if response := x.base_request(url, args) {
			if response.status < 300 {
				return response
			}

			// redirect
			url = response.headers.get('Location') or {
				return value.new_error('KeyError', "'location'")
			}
			if url == '' {
				return value.new_error('IndexError', 'string index out of range')
			}
			if url[0] == `/` {
				url = x.root + url
				continue
			}
			root, rest := split(url)!
			if root !in s.cf_domains {
				continue
			}
			x.log.debug("Redirect to known CF challenge domain '${root}'")
			path = rest
		} else {
			exc := exception.get(err) or { return err }
			if !exc.kind.is_a(.http) || exc.status != 403 {
				return err
			}

			// CF challenge
			root, rest := split(url)!
			if root !in s.cf_domains {
				s.cf_domains << root
			}
			x.log.debug("Added '${root}' to CF challenge domains")
			path = rest

			domain := root.all_after_last('/')
			if domain in s.domains {
				s.domains = s.domains.filter(it != domain)
				if s.domains.len == 0 {
					return exception.abort('All Bunkr domains require solving a CF challenge')
				}
			}
		}

		// select alternative domain
		x.root = 'https://' + random.choice(s.domains)
		x.log.debug("Trying '${x.root}' as fallback")
		url = x.root + path
	}
}

fn (mut x BunkrAlbum) fetch_album(album_id string) !(Files, Value) {
	// album metadata
	page := x.request('${x.root}/a/${album_id}?advanced=1')!.text()
	title := text.unescape(text.unescape(text.extr(page, 'property="og:title" content="',
		'"')))

	// files
	items := text.extr(page, 'window.albumFiles = [', '</script>').split('\n},\n')

	return x.extract_files(items), value.dict({
		'album_id':   v(album_id)
		'album_name': v(title)
		'album_size': v(text.extr(page, '<span class="font-semibold">(', ')'))
		'count':      v(items.len)
	})
}

fn (mut x BunkrAlbum) extract_files(items []string) Files {
	return fn [mut x, items] (emit Emit) ! {
		for item in items#[x.offset..] {
			file := x.extract_item(item) or {
				if exception.is_a(err, .control) {
					return err
				}
				x.log.error('${exception.name(err)}: ${err.msg()}')
				x.log.debug(item)
				x.log.traceback(err)
				if exc := exception.get(err) {
					if exc.kind == .http && exc.status == 400
						&& exc.response.url.starts_with(root_api) {
						return exception.abort('Album deleted')
					}
				}
				continue
			}
			emit(file)!
		}
	}
}

fn (mut x BunkrAlbum) extract_item(item string) !Value {
	data_id := text.strip(text.extr(item, ' id: ', ','))
	file := x.extract_file(data_id)!

	file.set('name', util.json_loads(text.extr(item, 'original:', ',\n').replace("\\'", "'"))!)
	file.set('slug', util.json_loads(text.extr(item, 'slug: ', ',\n').replace("\\'", "'"))!)
	file.set('uuid', text.extr(item, 'name: "', '.'))
	file.set('size', text.parse_int(text.extr(item, 'size:  ', ' ,\n')))
	file.set('date', dt.parse(text.extr(item, 'timestamp: "', '"'), '%H:%M:%S %d/%m/%Y'))
	tn := text.extr(item, 'thumbnail: ', ',\n').replace("\\'", "'")
	file.set('thumbnail', if tn != '' { util.json_loads(tn)! } else { value.none_ })

	return file
}

fn (mut x BunkrAlbum) extract_file(data_id string) !Value {
	// request_json() adds to these headers
	headers := v({
		'Referer': root_api + '/'
		'Origin':  root_api
	})

	file := x.request_json(x.endpoint,
		method:  'POST'
		headers: headers
		json:    v({
			'id': data_id
		})
	)!

	path := file.at('path')!
	sign := x.request_json(root_sign + '/sign',
		params:  value.dict({
			'path': path
		})
		headers: headers
	)!
	if file.has('original') {
		sign.set('n', file.at('original')!)
	}

	headers.delete('Origin')
	return value.dict({
		'file':           v('${file.at('mediafiles')!}${path}?${build_query(sign)!}')
		'id_url':         v(data_id)
		'_http_headers':  headers
		'_http_validate': value.func('_validate', fn [mut x] (args []Value) !Value {
			return v(x.validate(args[0]))
		})
	})
}

// build_query is text.build_query(), which cannot quote null, true and the like.
fn build_query(params Value) !string {
	for _, val in params.items() {
		if !val.is_str() && (!val.is_int() || val.is_bool()) {
			return value.new_error('TypeError', 'quote_from_bytes() expected bytes')
		}
	}
	return text.build_query(params)
}

fn (mut x BunkrAlbum) validate(response Value) bool {
	url := response.get('url').str()
	if response.get('history').truthy()
		&& (url.ends_with('/maint.mp4') || url.ends_with('/maintenance-vid.mp4')) {
		x.log.warning('File server in maintenance mode')
		return false
	}
	return true
}

fn split(url string) !(string, string) {
	pos := text.index(url, '/', 8) or {
		return value.new_error('ValueError', 'substring not found')
	}
	return url[..pos], url[pos..]
}

struct BunkrMedia {
	BunkrAlbum
}

fn (mut x BunkrMedia) items() ! {
	lolisafe.items(mut x)!
}

fn (mut x BunkrMedia) fetch_album(path string) !(Files, Value) {
	page, file := x.fetch_file(path) or {
		x.log.error('${exception.name(err)}: ${err.msg()}')
		return lolisafe.list_files(new_list()), new_dict()
	}

	album_id := text.extr(page, ' href="../a/', '"')
	info := x.cache('bunkr._album_info-${album_id}', fn [mut x, album_id] () !Value {
		return x.album_info(album_id)
	})!
	return lolisafe.list_files(v([file])), value.dict({
		'album_id':   info.idx(0)!
		'album_name': info.idx(1)!
		'album_size': info.idx(2)!
		'count':      v(1)
	})
}

fn (mut x BunkrMedia) fetch_file(path string) !(string, Value) {
	page := x.request(x.root + path)!.text()
	data_id := text.extr(page, 'data-file-id="', '"')
	file := x.extract_file(data_id)!
	_, _, name := text.rpartition(text.extr(page, '<h1', '<'), '>')
	file.set('name', text.unquote(text.unescape(name)))
	file.set('slug', path.all_after_last('/'))
	file.set('uuid', text.extr(page, '/thumbs/', '.'))
	tn := text.extr(page, 'property="og:image" content="', '"')
	file.set('thumbnail', if tn != '' { v(text.unescape(tn)) } else { value.none_ })
	return page, file
}

fn (mut x BunkrMedia) album_info(album_id string) Value {
	if album_id != '' {
		if response := x.request('${x.root}/a/${album_id}') {
			page := response.text()
			return v([
				album_id,
				text.unescape(text.unescape(text.extr(page, 'property="og:title" content="',
					'"'))),
				text.extr(page, '<span class="font-semibold">(', ')'),
			])
		}
	}
	return v([v(album_id), v(''), v(-1)])
}

struct BunkrDirectLink {
	BunkrMedia
}

fn (mut x BunkrDirectLink) items() ! {
	lolisafe.items(mut x)!
}

fn (mut x BunkrDirectLink) fetch_album(path string) !(Files, Value) {
	return x.BunkrMedia.fetch_album('/f' + path)!
}
