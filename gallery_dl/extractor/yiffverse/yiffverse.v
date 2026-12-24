// Copyright 2024-2026n Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://yiffverse.com/
module yiffverse

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?yiffverse\.com'

// site is what the classes have in common.
const site = Class{
	category:     'yiffverse'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}.{extension}'
	root:         'https://yiffverse.com'
}

pub const classes = [
	Class{
		...site
		name:        'YiffversePostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'https://yiffverse.com/post/12345'
		new:         fn () Site {
			return &YiffversePost{}
		}
	},
	Class{
		...site
		name:          'YiffversePlaylistExtractor'
		subcategory:   'playlist'
		directory_fmt: ['{category}', '{playlist_id}']
		archive_fmt:   'p_{playlist_id}_{id}'
		pattern:       base_pattern + r'/playlist/(\d+)'
		example:       'https://yiffverse.com/playlist/12345'
		new:           fn () Site {
			return &YiffversePlaylist{}
		}
	},
	Class{
		...site
		name:          'YiffverseTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/(?:tag/([^/?#]+))?(?:/?\?([^#]+))?(?:$|#)'
		example:       'https://yiffverse.com/tag/TAG'
		new:           fn () Site {
			return &YiffverseTag{}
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

struct Yiffverse {
	booru.BooruExtractor
}

fn (mut x Yiffverse) init() ! {
	x.per_page = 30
}

fn (mut x Yiffverse) file_url(post Value) !Value {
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

fn (mut x Yiffverse) prepare(post Value) ! {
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

fn (mut x Yiffverse) tags(post Value, _ string) ! {
	if !post.has('tags') {
		post.update(x.fetch_post(post.at('id')!.str())!)
	}

	tags := new_dict()
	for tag in post.at('tags')!.iter()! {
		tags.setdefault(tag.at('type')!.repr(), value.new_list()).push(tag.at('value')!)
	}
	for typ, values in tags.items() {
		name := tag_types[typ] or { return value.new_error('KeyError', typ) }
		post.set('tags_' + name, values)
	}
}

fn (mut x Yiffverse) fetch_post(post_id string) !Value {
	url := '${x.root}/api/v2/post/${post_id}'
	return x.request_json(url)!
}

fn (mut x Yiffverse) pagination(endpoint string, params Value, emit Emit) ! {
	url := '${x.root}/api${endpoint}'

	params.set('sortOrder', 1)
	params.set('status', 2)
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

struct YiffversePost {
	Yiffverse
}

fn (mut x YiffversePost) items() ! {
	booru.items(mut x)!
}

fn (mut x YiffversePost) posts(emit Emit) ! {
	emit(x.fetch_post(x.group(0))!)!
}

struct YiffversePlaylist {
	Yiffverse
}

fn (mut x YiffversePlaylist) items() ! {
	booru.items(mut x)!
}

fn (mut x YiffversePlaylist) metadata() !Value {
	return value.dict({
		'playlist_id': v(x.group(0))
	})
}

fn (mut x YiffversePlaylist) posts(emit Emit) ! {
	endpoint := '/v2/post/search/playlist/' + x.group(0)
	x.pagination(endpoint, new_dict(), emit)!
}

struct YiffverseTag {
	Yiffverse
mut:
	tags_ []string
	type_ Value
}

fn (mut x YiffverseTag) init() ! {
	x.Yiffverse.init()!
	params := text.parse_query(x.group(1))

	tag := x.group(0)
	if tag != '' {
		x.tags_ << text.unquote(tag)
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

fn (mut x YiffverseTag) items() ! {
	booru.items(mut x)!
}

fn (mut x YiffverseTag) metadata() !Value {
	return value.dict({
		'search_tags': v(x.tags_.join(' '))
	})
}

fn (mut x YiffverseTag) posts(emit Emit) ! {
	endpoint := '/v2/post/search/root'
	params := value.dict({
		'includeTags': v(x.tags_.map(it.replace('_', ' ')))
	})
	if !x.type_.is_none() {
		params.set('type', x.type_)
	}
	x.pagination(endpoint, params, emit)!
}
