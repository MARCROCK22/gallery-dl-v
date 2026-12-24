// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tenor.com/
module tenor

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?tenor\.com/(?:\w\w(?:-\w\w)?/)?'

// site is what the classes have in common.
const site = Class{
	category:         'tenor'
	filename_fmt:     '{id}{title:? //}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://tenor.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'TenorImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'view/(?:[^/?#]*-)?(\d+)'
		example:     'https://tenor.com/view/SLUG-1234567890'
		new:         fn () Site {
			return &TenorImage{}
		}
	},
	Class{
		...site
		name:          'TenorSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + 'search/([^/?#]+)'
		example:       'https://tenor.com/search/QUERY'
		new:           fn () Site {
			return &TenorSearch{}
		}
	},
	Class{
		...site
		name:          'TenorUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '@{user[username]}']
		pattern:       base_pattern + '(?:users|official)/([^/?#]+)'
		example:       'https://tenor.com/users/USER'
		new:           fn () Site {
			return &TenorUser{}
		}
	},
]

// Tenor is the base of the tenor extractors.
struct Tenor {
	extractor.Extractor
mut:
	formats Value
}

// TenorSite is a site whose items() is gif_items().
interface TenorSite {
	Site
mut:
	formats Value
	// gifs emits the relevant GIF objects.
	gifs(emit Emit) !
}

fn (mut x Tenor) init() ! {
	formats := x.config('format')
	x.formats = if formats.is_none() {
		v(['gif', 'mp4', 'webm', 'webp'])
	} else if formats.is_str() {
		v(formats.s.split(','))
	} else {
		formats
	}
}

// gif_items is upstream's TenorExtractor.items().
fn gif_items(mut s TenorSite) ! {
	mut x := s.base()
	formats := s.formats

	s.gifs(fn [mut x, formats] (gif Value) ! {
		format := extract_format(gif, formats)!
		if !format.truthy() {
			x.log.warning('${gif.get('id')}: Selected format(s) not available')
			return
		}

		url := format.at('url')!.str()
		title := pop_or_empty(gif, 'h1_title').as_str('endswith')!
		gif.set('title', if title.ends_with(' GIF') { title[..title.len - 4] } else { title })
		dims := format.at('dims')!
		format.delete('dims')
		if dims.truthy() {
			if dims.len() != 2 {
				return value.new_error('ValueError', 'expected 2 values to unpack, got ${dims.len()}')
			}
			gif.set('width', dims.idx(0)!)
			gif.set('height', dims.idx(1)!)
		} else {
			gif.set('width', 0)
			gif.set('height', 0)
		}
		gif.set('description', pop_or_empty(gif, 'content_description'))
		gif.set('id_format', text.rsplit(url, '/', 2)[1] or {
			return value.new_error('IndexError', 'list index out of range')
		})
		gif.set('format', format.at('name')!)
		gif.set('duration', format.at('duration')!)
		gif.set('size', format.at('size')!)
		gif.set('date', dt.parse_ts(gif.at('created')!))

		x.yield_directory(gif)!
		x.yield_url(url, text.nameext_from_url(url, gif))!
	})!
}

// pop_or_empty is Python's d.pop(key, "").
fn pop_or_empty(d Value, key string) Value {
	return if d.has(key) { d.pop(key) } else { v('') }
}

fn extract_format(gif Value, formats Value) !Value {
	media_formats := gif.at('media_formats')!
	for format in formats.iter()! {
		if media_formats.contains(format) {
			media := media_formats.at(format.str())!
			media.set('name', format)
			return media
		}
	}
	return value.none_
}

fn (mut x Tenor) search_results(query string, emit Emit) ! {
	url := 'https://tenor.googleapis.com/v2/search'
	params := value.dict({
		'appversion':    v('browser-r20250225-1')
		'prettyPrint':   v('false')
		'key':           v('AIzaSyC-P6_qz3FzCoXGLk6tgitZo4jEJ5mLzD8')
		'client_key':    v('tenor_web')
		'locale':        v('en')
		'anon_id':       v('')
		'q':             v(query)
		'limit':         v('50')
		'contentfilter': v('low')
		'media_filter':  v('gif,gif_transparent,mediumgif,tinygif,tinygif_transparent,webp,webp_transparent,tinywebp,tinywebp_transparent,tinymp4,mp4,webm,originalgif,gifpreview')
		'fields':        v('next,results.id,results.media_formats,results.title,results.h1_title,results.long_title,results.itemurl,results.url,results.created,results.user,results.shares,results.embed,results.hasaudio,results.policy_status,results.source_id,results.flags,results.tags,results.content_rating,results.bg_color,results.legacy_info,results.geographic_restriction,results.content_description')
		'pos':           value.none_
		'component':     v('web_desktop')
	})
	headers := {
		'Referer': x.root + '/'
		'Origin':  x.root
	}

	for {
		data := x.request_json(url, params: params, headers: headers)!

		for gif in data.at('results')!.iter()! {
			emit(gif)!
		}

		params.set('pos', data.get('next'))
		if !params.get('pos').truthy() {
			return
		}
	}
}

// metadata is called by nothing, neither here nor in upstream.
fn (mut x Tenor) metadata() Value {
	return v(false)
}

struct TenorImage {
	Tenor
}

fn (mut x TenorImage) items() ! {
	gif_items(mut x)!
}

fn (mut x TenorImage) gifs(emit Emit) ! {
	url := '${x.root}/view/${x.group(0)}'
	page := x.request(url)!.text()
	pos := page.index('id="store-cache"') or {
		return value.new_error('ValueError', 'substring not found')
	}
	cache, end := text.extract(page, '>', '</script>', pos)
	if end == pos {
		return value.new_error('TypeError', "expected string or bytes-like object, got 'NoneType'")
	}
	data := util.json_loads(cache)!

	by_id := data.at('gifs', 'byId')!.values()
	if by_id.len == 0 {
		return value.new_error('KeyError', "'popitem(): dictionary is empty'")
	}
	emit(by_id.last().at('results')!.idx(0)!)!
}

struct TenorSearch {
	Tenor
}

fn (mut x TenorSearch) items() ! {
	gif_items(mut x)!
}

fn (mut x TenorSearch) gifs(emit Emit) ! {
	mut query := text.unquote(x.group(0))
	rest, _, last := text.rpartition(query, '-')
	if last == 'gifs' {
		query = rest
	}
	search_tags := query.replace('-', ' ')
	x.kwdict.set('search_tags', search_tags)

	x.search_results(search_tags, emit)!
}

struct TenorUser {
	Tenor
}

fn (mut x TenorUser) items() ! {
	gif_items(mut x)!
}

fn (mut x TenorUser) gifs(emit Emit) ! {
	x.search_results('@' + x.group(0), emit)!
}
