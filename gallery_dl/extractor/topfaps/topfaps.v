// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://topfaps.com
module topfaps

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?topfaps\.com'

// site is what the classes have in common.
const site = Class{
	category:       'topfaps'
	directory_fmt:  ['{category}', '{creator}']
	filename_fmt:   '{id}_{filename}.{extension}'
	archive_fmt:    '{type}_{id}'
	root:           'https://topfaps.com'
	cookies_domain: '.topfaps.com'
}

pub const classes = [
	Class{
		...site
		name:        'TopfapsModelExtractor'
		subcategory: 'model'
		pattern:     base_pattern + r'/model/([^/?#]+)(?:/?\?([^#]+))?'
		example:     'https://topfaps.com/model/CREATOR'
		new:         fn () Site {
			return &TopfapsModel{}
		}
	},
	Class{
		...site
		name:        'TopfapsPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(photo|video)/(\d+)'
		example:     'https://topfaps.com/photo/12345'
		new:         fn () Site {
			return &TopfapsPost{}
		}
	},
]

const stream_token = re.re(r'[A-Za-z0-9+/=]{120,}')
const photo_src = re.re(r'data-fancybox[^>]*\ssrc="([^"]+)"')

// Topfaps is the base of the topfaps extractors.
struct Topfaps {
	extractor.Extractor
}

// decode_stream decodes 'stream_url_play' into a playable URL.
//
// The token is a reversed base64 string, padded with 16 junk characters at both ends.
fn decode_stream(token string) ?string {
	chars := token.runes()
	if chars.len <= 32 {
		return none
	}
	url := util.b64decode(chars[16..chars.len - 16].reverse().string()) or { return none }
	return if url.starts_with('http') { url } else { none }
}

// video_url prepares the HLS download via yt-dlp and returns the 'ytdl:' URL.
fn (mut x Topfaps) video_url(url string, data Value) string {
	x.log.debug('Stream URL: ${url}')
	data.set('extension', 'mp4')
	data.set('_ytdl_manifest', 'hls')
	data.set('_ytdl_manifest_headers', value.dict({
		'Referer':    v(x.root + '/')
		'Origin':     v(x.root)
		'User-Agent': if useragent := x.session.headers.get('User-Agent') {
			v(useragent)
		} else {
			value.none_
		}
	}))
	return 'ytdl:' + url
}

// find_stream looks for a playable stream URL in a video page.
fn find_stream(page string) ?string {
	// obfuscated token (same format as 'stream_url_play')
	for token in stream_token.findall(page) {
		if url := decode_stream(token) {
			return url
		}
	}
	return none
}

// media_from_item builds (url, kwdict) from an entry of the JSON API.
fn (mut x Topfaps) media_from_item(item Value, creator string) !(string, Value) {
	is_video := item.get('type') == v(1)
	id := item.at('id')!
	data := value.dict({
		'id':           id
		'title':        v(text.unescape(item.get('title').or_(v('')).str()))
		'views':        item.get('count_views')
		'date':         v(dt.parse_iso(item.get('published_date')))
		'creator':      v(creator)
		'model_id':     item.get('model_id')
		'product_code': item.get('product_code')
		'type':         v(if is_video { 'video' } else { 'photo' })
		'thumbnail':    item.get('thumbnail')
	})

	if is_video {
		token := item.get('stream_url_play')
		if token.is_str() {
			if url := decode_stream(token.str()) {
				data.set('filename', id.str())
				return x.video_url(url, data), data
			}
		}
		x.log.warning('${id}: Unable to decode video URL')
		return '', value.none_
	}

	image := item.get('image')
	if image.truthy() {
		url := image.str()
		return url, text.nameext_from_url(url, data)
	}
	x.log.warning('${id}: No image URL found')
	return '', value.none_
}

// TopfapsModel is for a model's posts on topfaps.com.
struct TopfapsModel {
	Topfaps
}

fn (mut x TopfapsModel) items() ! {
	creator := x.group(0)
	query := text.parse_query(x.group(1))

	mtype := text.lower(query.get('type').or_(v('all')).str())
	types := if mtype == 'all' { ['photos', 'videos'] } else { [mtype] }
	order := query.get('order').or_(v('0')).str()

	for typ in types {
		x.pagination(creator, typ, order, fn [mut x, creator] (item Value) ! {
			url, data := x.media_from_item(item, creator)!
			if url == '' {
				return
			}
			x.yield_directory(data)!
			x.yield_url(url, data)!
		})!
	}
}

fn (mut x TopfapsModel) pagination(creator string, mtype string, order string, emit Emit) ! {
	url := '${x.root}/model/${creator}'
	headers := {
		'Accept':           '*/*'
		'Accept-Language':  'en-US,en;q=0.9'
		'X-Requested-With': 'XMLHttpRequest'
		'Referer':          url
	}
	mut pnum := 1
	mut seen := map[string]bool{}

	for {
		response := x.request(url,
			params:  value.dict({
				'page':  v(pnum)
				'type':  v(mtype)
				'order': v(order)
			})
			headers: headers
		)!
		page := response.text()
		data := util.json_loads(page) or {
			content_type := response.headers.get('content-type') or { 'None' }
			start := value.slice(page, 0, 500)
			x.log.error('Unexpected non-JSON response (status ${response.status}, ${content_type}): ${start}')
			return
		}
		if !data.is_list() || !data.truthy() {
			return
		}

		mut new := 0
		for item in data.arr() {
			pid := item.at('id')!.hash_key()!
			if pid in seen {
				continue
			}
			seen[pid] = true
			new++
			emit(item)!
		}

		// stop if the server repeats pages beyond the last one
		if new == 0 {
			return
		}
		pnum++
	}
}

// TopfapsPost is for individual photo/video posts on topfaps.com.
struct TopfapsPost {
	Topfaps
}

fn (mut x TopfapsPost) items() ! {
	ptype, post_id := x.group(0), x.group(1)
	page := x.request('${x.root}/${ptype}/${post_id}')!.text()

	title := text.strip(text.unescape(text.extr(page, 'class="img-fluid w-100 thumbnail" alt="',
		'"')))
	mut creator := text.extr(page, 'href="/model/', '"')
	if creator == '' {
		creator = text.extr(page, 'href="${x.root}/model/', '"')
	}
	if creator == '' {
		creator = 'unknown'
	}

	data := value.dict({
		'id':      v(text.parse_int(post_id))
		'title':   v(title)
		'creator': v(creator.trim('/'))
		'type':    v(ptype)
	})

	mut url := ''
	if ptype == 'photo' {
		url = text.extr(page, 'data-fancybox="" src="', '"')
		if url == '' {
			m := photo_src.search(page) or { return exception.not_found('photo') }
			url = m.group(1)
		}
		text.nameext_from_url(url, data)
	} else {
		url = find_stream(page) or {
			x.log.error('${post_id}: Unable to find video stream')
			return exception.not_found('video')
		}
		data.set('filename', post_id)
		url = x.video_url(url, data)
	}

	x.yield_directory(data)!
	x.yield_url(url, data)!
}
