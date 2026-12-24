// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://furry34.com/
module furry34

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?furry34\.com'

// site is what the classes have in common.
const site = Class{
	category:     'furry34'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}.{extension}'
	root:         'https://furry34.com'
}

pub const classes = [
	Class{
		...site
		name:        'Furry34PostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'https://furry34.com/post/12345'
		new:         fn () Site {
			return &Furry34Post{}
		}
	},
	Class{
		...site
		name:          'Furry34PlaylistExtractor'
		subcategory:   'playlist'
		directory_fmt: ['{category}', '{playlist_id}']
		archive_fmt:   'p_{playlist_id}_{id}'
		pattern:       base_pattern + r'/playlists/view/(\d+)'
		example:       'https://furry34.com/playlists/view/12345'
		new:           fn () Site {
			return &Furry34Playlist{}
		}
	},
	Class{
		...site
		name:          'Furry34TagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/(?:([^/?#]+))?(?:/?\?([^#]+))?(?:$|#)'
		example:       'https://furry34.com/TAG'
		new:           fn () Site {
			return &Furry34Tag{}
		}
	},
]

const root_cdn = 'https://furry34com.b-cdn.net'

const tag_types = {
	'None': 'general'
	'1':    'general'
	'2':    'copyright'
	'4':    'character'
	'8':    'artist'
	'16':   'system'
	'32':   'meta'
}

const formats = [
	['100', 'mov.mp4'],
	['101', 'mov720.mp4'],
	['102', 'mov480.mp4'],
	['10', 'pic.jpg'],
]

struct Furry34 {
	booru.BooruExtractor
}

fn (mut x Furry34) init() ! {
	x.per_page = 30
}

fn (mut x Furry34) file_url(post Value) !Value {
	files := post.at('files')!
	mut format, mut extension := '', ''
	for f in formats {
		extension = f[1]
		if files.contains(f[0]) {
			format = f[0]
			break
		}
	}
	if format == '' {
		keys := files.iter()!
		if keys.len == 0 {
			return value.stop_iteration()
		}
		format = keys[0].str()
	}

	post_id := post.at('id')!
	root := if files.at(format)!.idx(0)!.truthy() { root_cdn } else { x.root }
	url := '${root}/posts/${post_id.to_int()!.int() / 1000}/${post_id}/${post_id}.${extension}'
	post.set('file_url', url)
	post.set('format_id', format)
	post.set('format', extension.all_before('.'))

	return v(url)
}

fn (mut x Furry34) prepare(post Value) ! {
	post.delete('files')
	post.set('date', dt.parse_iso(post.at('created')!))
	filename, _, format := text.rpartition(post.at('filename')!.as_str('rpartition')!, '.')
	post.set('filename', filename)
	post.set('format', format)
	if post.has('tags') {
		mut tags := []Value{}
		for tag in post.at('tags')!.iter()! {
			tags << tag.at('value')!
		}
		post.set('tags', tags)
	}
}

fn (mut x Furry34) tags(post Value, _ string) ! {
	if !post.has('tags') {
		post.update(x.fetch_post(post.at('id')!.str())!)
	}

	tags := new_dict()
	for tag in post.at('tags')!.iter()! {
		tags.setdefault(tag.at('type')!.or_(v(1)).repr(), value.new_list()).push(tag.at('value')!)
	}
	for typ, values in tags.items() {
		name := tag_types[typ] or { return value.new_error('KeyError', typ) }
		post.set('tags_' + name, values)
	}
}

fn (mut x Furry34) fetch_post(post_id string) !Value {
	url := '${x.root}/api/v2/post/${post_id}'
	return x.request_json(url)!
}

fn (mut x Furry34) pagination(endpoint string, params Value, emit Emit) ! {
	url := '${x.root}/api${endpoint}'

	params.set('sortBy', 0)
	params.set('take', x.per_page)
	threshold := x.per_page

	for {
		data := x.request_json(url, method: 'POST', json: params)!

		items := data.at('items')!.iter()!
		for post in items {
			emit(post)!
		}

		if items.len < threshold {
			return
		}
		params.set('cursor', data.get('cursor'))
	}
}

struct Furry34Post {
	Furry34
}

fn (mut x Furry34Post) items() ! {
	booru.items(mut x)!
}

fn (mut x Furry34Post) posts(emit Emit) ! {
	emit(x.fetch_post(x.group(0))!)!
}

struct Furry34Playlist {
	Furry34
}

fn (mut x Furry34Playlist) items() ! {
	booru.items(mut x)!
}

fn (mut x Furry34Playlist) metadata() !Value {
	return value.dict({
		'playlist_id': v(x.group(0))
	})
}

fn (mut x Furry34Playlist) posts(emit Emit) ! {
	endpoint := '/v2/post/search/playlist/' + x.group(0)
	x.pagination(endpoint, new_dict(), emit)!
}

struct Furry34Tag {
	Furry34
mut:
	tags_ []string
	type_ Value
}

fn (mut x Furry34Tag) init() ! {
	x.Furry34.init()!
	params := text.parse_query(x.group(1))

	tag := x.group(0)
	if tag != '' {
		x.tags_ << text.unquote(text.unquote(tag)).split('|')
	}
	if params.has('tags') {
		x.tags_ << params.get('tags').str().split('|')
	}

	x.type_ = match params.get('type').str() {
		'video' { v(1) }
		'image' { v(0) }
		else { value.none_ }
	}
}

fn (mut x Furry34Tag) items() ! {
	booru.items(mut x)!
}

fn (mut x Furry34Tag) metadata() !Value {
	return value.dict({
		'search_tags': v(x.tags_.join(' '))
	})
}

fn (mut x Furry34Tag) posts(emit Emit) ! {
	endpoint := '/v2/post/search/root'
	params := value.dict({
		'includeTags': v(x.tags_.map(it.replace('_', ' ')))
	})
	if !x.type_.is_none() {
		params.set('type', x.type_)
	}
	x.pagination(endpoint, params, emit)!
}
