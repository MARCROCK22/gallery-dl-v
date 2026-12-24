// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://rule34.world/ and https://rule34.xyz/
module rule34xyz

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?rule34\.(xyz|world)'

// site is what the classes have in common.
const site = Class{
	category:     'rule34xyz'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}.{extension}'
	root:         'https://rule34.xyz'
}

pub const classes = [
	Class{
		...site
		name:        'Rule34xyzPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'https://rule34.xyz/post/12345'
		new:         fn () Site {
			return &Rule34xyzPost{}
		}
	},
	Class{
		...site
		name:          'Rule34xyzPlaylistExtractor'
		subcategory:   'playlist'
		directory_fmt: ['{category}', '{playlist_id}']
		archive_fmt:   'p_{playlist_id}_{id}'
		pattern:       base_pattern + r'/playlists/view/(\d+)'
		example:       'https://rule34.xyz/playlists/view/12345'
		new:           fn () Site {
			return &Rule34xyzPlaylist{}
		}
	},
	Class{
		...site
		name:          'Rule34xyzTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + '/([^/?#]+)\$'
		example:       'https://rule34.xyz/TAG'
		new:           fn () Site {
			return &Rule34xyzTag{}
		}
	},
]

const tag_types = {
	'None': 'general'
	'0':    'general'
	'1':    'general'
	'2':    'copyright'
	'4':    'character'
	'8':    'artist'
	'16':   'system'
	'32':   'meta'
}

const formats = {
	'10':  'pic.jpg'
	'100': 'mov.mp4'
	'101': 'mov720.mp4'
	'102': 'mov480.mp4'
}

struct Rule34xyz {
	booru.BooruExtractor
mut:
	root_cdn string = 'https://rule34xyz.b-cdn.net'
	formats  Value
}

fn (mut x Rule34xyz) setup() ! {
	if x.group(0) == 'world' {
		x.set_category('rule34world', x.cls.subcategory)
		x.root = 'https://rule34.world'
		x.root_cdn = 'https://rule34storage.b-cdn.net'
	}
}

fn (mut x Rule34xyz) init() ! {
	x.per_page = 60
	x.formats = x.config('format')
	if x.formats.is_str() && x.formats.s != '' {
		x.formats = v(x.formats.s.split(','))
	} else if !x.formats.truthy() {
		x.formats = v(['100', '101', '102', '10'])
	}
}

fn (mut x Rule34xyz) file_url(post Value) !Value {
	files := post.at('files')!
	if files.is_none() {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}

	mut format := value.none_
	for f in x.formats.iter()! {
		if files.contains(f) {
			format = f
			break
		}
	}
	if format.is_none() {
		x.log.warning('${post.at('id')!}: Requested format not available')
		// upstream goes on with the first file, but has no extension for it: the post is skipped
		return value.new_error('UnboundLocalError',
			"cannot access local variable 'extension' where it is not associated with a value")
	}
	extension := formats[format.str()] or {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'partition'")
	}

	post_id := post.at('id')!
	root := if files.at(format.str())!.idx(0)!.truthy() { x.root_cdn } else { x.root }
	url := '${root}/posts/${post_id.to_int()!.int() / 1000}/${post_id}/${post_id}.${extension}'
	post.set('file_url', url)
	post.set('format_id', format)
	post.set('format', extension.all_before('.'))

	return v(url)
}

fn (mut x Rule34xyz) prepare(post Value) ! {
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

fn (mut x Rule34xyz) tags(post Value, _ string) ! {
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

fn (mut x Rule34xyz) fetch_post(post_id string) !Value {
	url := '${x.root}/api/v2/post/${post_id}'
	return x.request_json(url)!
}

fn (mut x Rule34xyz) pagination(endpoint string, params Value, emit Emit) ! {
	url := '${x.root}/api${endpoint}'

	mut skip := x.page_start * x.per_page
	params.set('Skip', skip)
	params.set('take', x.per_page)
	params.set('CountTotal', false)
	params.set('IncludeLinks', true)
	params.set('OrderBy', 0)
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
		skip += x.per_page
		params.set('Skip', skip)
		params.set('cursor', data.at('cursor')!)
	}
}

fn (mut x Rule34xyz) login() ! {
	username, password := x.get_auth_info()!
	if username != '' {
		x.session.headers.set('Authorization', x.cache('rule34xyz._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		},
			exp: 3650 * 86400
			mem: false
		)!.str())
	}
}

fn (mut x Rule34xyz) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	url := x.root + '/api/v2/auth/signin'
	data := v({
		'email':    username
		'password': password
	})
	response := x.request_json(url, method: 'POST', json: data, fatal: .no)!

	jwt := response.get('jwt')
	if jwt.truthy() {
		return v('Bearer ' + jwt.str())
	}
	msg := response.get('message')
	return exception.authentication(if msg.truthy() { '"${msg}"' } else { '' })
}

struct Rule34xyzPost {
	Rule34xyz
}

fn (mut x Rule34xyzPost) items() ! {
	booru.items(mut x)!
}

fn (mut x Rule34xyzPost) posts(emit Emit) ! {
	emit(x.fetch_post(x.group(1))!)!
}

struct Rule34xyzPlaylist {
	Rule34xyz
}

fn (mut x Rule34xyzPlaylist) items() ! {
	booru.items(mut x)!
}

fn (mut x Rule34xyzPlaylist) metadata() !Value {
	return value.dict({
		'playlist_id': v(x.group(1))
	})
}

fn (mut x Rule34xyzPlaylist) posts(emit Emit) ! {
	endpoint := '/v2/post/search/playlist/' + x.group(1)
	x.pagination(endpoint, new_dict(), emit)!
}

struct Rule34xyzTag {
	Rule34xyz
mut:
	tags_ []string
}

fn (mut x Rule34xyzTag) items() ! {
	booru.items(mut x)!
}

fn (mut x Rule34xyzTag) metadata() !Value {
	x.tags_ = text.unquote(text.unquote(x.group(1)).replace('_', ' ')).split('|')
	return value.dict({
		'search_tags': v(x.tags_.join(', '))
	})
}

fn (mut x Rule34xyzTag) posts(emit Emit) ! {
	endpoint := '/v2/post/search/root'
	params := value.dict({
		'includeTags': v(x.tags_)
	})
	x.pagination(endpoint, params, emit)!
}
