// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://pholder.com/
module pholder

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?pholder\.com'

// site is what the classes have in common.
const site = Class{
	category:         'pholder'
	directory_fmt:    ['{category}', '{subredditTitle}']
	filename_fmt:     '{id}{gallery_id:? / /}{title:? //[:225]}.{extension}'
	archive_fmt:      '{id}_{filename}_{gallery_id:? / /}'
	root:             'https://pholder.com'
	referer:          false
	request_interval: '2.0-4.0'
}

pub const classes = [
	Class{
		...site
		name:        'PholderSubredditExtractor'
		subcategory: 'subreddit'
		pattern:     base_pattern + r'(/r/([^/?#]+))(?:/?\?([^#]+))?'
		example:     'https://pholder.com/r/SUBREDDIT'
		new:         fn () Site {
			return &Pholder{}
		}
	},
	Class{
		...site
		name:        'PholderUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'(/u/[^/?#]+)(?:/?\?([^#]+))?'
		example:     'https://www.pholder.com/u/USER'
		new:         fn () Site {
			return &Pholder{}
		}
	},
	Class{
		...site
		name:        'PholderSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + '/(.*)'
		example:     'https://www.pholder.com/SEARCH'
		new:         fn () Site {
			return &Pholder{}
		}
	},
]

struct Pholder {
	extractor.Extractor
}

fn (mut x Pholder) init() ! {
	values := x.cache('pholder._cookies-', fn () !Value {
		return value.none_
	}, exp: 86400, mem: false)!
	if values.truthy() {
		domain := x.root[8..]
		bcs := values.idx(0)!
		if bcs.is_none() {
			// requests removes a cookie that is set to None
			x.cookies.delete('_bcs', domain)
		} else {
			x.cookies.set('_bcs', bcs.str(), domain)
		}
		x.cookies.set('_bcc', values.idx(1)!.str(), domain)
	}
}

fn (mut x Pholder) parse_window_data(html string) !Value {
	// sometimes, window.data content is split across multiple script
	// blocks.
	tag_prefix := 'window_data = '.len
	mut window_data_content := ''
	mut split_data := false

	for tag in text.split_html(html) {
		if tag.starts_with('window.data = ') {
			if data := util.json_loads(tag[tag_prefix..]) {
				return data
			}
			split_data = true
		}

		if split_data {
			window_data_content += tag
			if data := util.json_loads(window_data_content[tag_prefix..]) {
				return data
			}
		}
	}

	return exception.abort('Could not locate window.data JSON.')
}

fn solve_challenge(html string) !string {
	mut extr := text.extract_from(html)
	ts := parse_js_int(extr.get('_t=', ','))!
	ip := parse_js_int(extr.get('_b=', ';'))!
	vl := parse_js_int(extr.get(',c=', ';'))!

	// The numbers are 32 bits wide, as in JavaScript.
	mut n := ts ^ ip ^ vl
	n ^= n >> 16
	n ^= n << 7
	n ^= n >> 3
	n ^= n << 17
	n ^= n >> 11

	ot := util.b36encode(ts ^ ip)
	return '${ot}.${util.b36encode(n)}'
}

// parse_js_int is `int(s, 0) & 0xFFFFFFFF`.
fn parse_js_int(s string) !u32 {
	n := value.parse_int(s, 0) or {
		return value.new_error('ValueError', 'invalid literal for int() with base 0: ${value.str_repr(s)}')
	}
	return u32(n.int())
}

fn (mut x Pholder) posts(page_url string) ! {
	mut page := 1
	params := value.dict({
		'page': v(page)
	})
	for {
		response := x.request(page_url, params: params)!
		html := response.text()

		if html.len_utf8() < 4096 {
			bcs := if cookie := response.cookies.get('_bcs') { v(cookie) } else { value.none_ }
			bcc := solve_challenge(html)!
			x.cookies.set('_bcc', bcc, x.root[8..])
			x.cache_update('pholder._cookies-', v([bcs, v(bcc)]), exp: 86400)
			continue
		}
		window_data := x.parse_window_data(html)!

		media := window_data.at('media')!
		for item in media.iter()! {
			data := item.at('_source')!
			data.set('date', dt.parse_ts(data.get('submitted_utc')))
			data.set('subredditTitle', if data.has('sub') { data.pop('sub') } else { v('') })

			id := item.at('_id')!.to_str()!
			if id.contains(':') {
				// this is a gallery
				// (can also see from item["is_gallery"])
				// pholder does not preserver gallery order, but assigns
				// each image a sub-id.
				post_id, _, gallery_id := text.partition(id, ':')
				data.set('id', post_id)
				data.set('gallery_id', gallery_id)
			} else {
				data.set('id', id)
				data.set('gallery_id', '')
			}

			x.yield_directory(data)!

			thumbnails := data.at('thumbnails')!.iter()!
			mut url := ''
			if thumbnails.len > 0 {
				// try to use highest-resolution URLs from thumbnails first.
				url = highest_resolution(thumbnails).at('url')!.as_str('rindex')!
				first := url.index(':') or {
					return value.new_error('ValueError', 'substring not found')
				}
				last := url.last_index(':') or { first }
				if last > first {
					// sometimes, thumbnail image URLs end with ":large" or
					// ":small", so we have to strip out any trailing
					// ":word" bits.
					url = url[..last]
				}
			} else {
				// Fallback to origin
				url = data.at('origin')!.str()
			}
			x.yield_url(url, text.nameext_from_url(url, data))!
		}

		if media.len() < 150 {
			break
		}

		page++
		params.set('page', page)
	}
}

fn (mut x Pholder) items() ! {
	url := '${x.root}/${x.group(0)}'
	x.posts(url)!
}

// highest_resolution is the first of the largest thumbnails.
fn highest_resolution(thumbnails []Value) Value {
	mut best := thumbnails[0]
	mut resolution := thumb_resolution(best)
	for thumbnail in thumbnails[1..] {
		n := thumb_resolution(thumbnail)
		if n > resolution {
			best, resolution = thumbnail, n
		}
	}
	return best
}

fn thumb_resolution(thumbnail Value) i64 {
	width := thumbnail.at('width') or { return 0 }.to_int() or { return 0 }
	height := thumbnail.at('height') or { return 0 }.to_int() or { return 0 }
	return width.int() * height.int()
}
