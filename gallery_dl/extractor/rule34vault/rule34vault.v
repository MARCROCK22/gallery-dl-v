// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://rule34vault.com/
module rule34vault

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?rule34vault\.com'

// site is what the classes have in common.
const site = Class{
	category:     'rule34vault'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}.{extension}'
	root:         'https://rule34vault.com'
}

pub const classes = [
	Class{
		...site
		name:        'Rule34vaultPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'https://rule34vault.com/post/12345'
		new:         fn () Site {
			return &Rule34vaultPost{}
		}
	},
	Class{
		...site
		name:          'Rule34vaultPlaylistExtractor'
		subcategory:   'playlist'
		directory_fmt: ['{category}', '{playlist_id}']
		archive_fmt:   'p_{playlist_id}_{id}'
		pattern:       base_pattern + r'/playlists/view/(\d+)'
		example:       'https://rule34vault.com/playlists/view/12345'
		new:           fn () Site {
			return &Rule34vaultPlaylist{}
		}
	},
	Class{
		...site
		name:          'Rule34vaultTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + '/(?!p(?:ost|laylists)/)([^/?#]+)'
		example:       'https://rule34vault.com/TAG'
		new:           fn () Site {
			return &Rule34vaultTag{}
		}
	},
]

const root_cdn = 'https://r34xyz.b-cdn.net'

const tag_types = {
	'None': 'general'
	'1':    'general'
	'2':    'copyright'
	'4':    'character'
	'8':    'artist'
	'16':   'system'
	'32':   'meta'
}

struct Rule34vault {
	booru.BooruExtractor
}

fn (mut x Rule34vault) init() ! {
	x.per_page = 100
}

fn (mut x Rule34vault) file_url(post Value) !Value {
	post_id := post.at('id')!
	extension := if post.at('type')! == v(0) { 'jpg' } else { 'mp4' }
	url := '${root_cdn}/posts/${post_id.to_int()!.int() / 1000}/${post_id}/${post_id}.${extension}'
	post.set('file_url', url)
	return v(url)
}

fn (mut x Rule34vault) prepare(post Value) ! {
	post.delete('files')
	post.set('date', dt.parse_iso(post.at('created')!))
	if post.has('tags') {
		mut tags := []Value{}
		for tag in post.at('tags')!.iter()! {
			tags << tag.at('value')!
		}
		post.set('tags', tags)
	}
}

fn (mut x Rule34vault) tags(post Value, _ string) ! {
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

fn (mut x Rule34vault) fetch_post(post_id string) !Value {
	url := '${x.root}/api/v2/post/${post_id}'
	return x.request_json(url)!
}

fn (mut x Rule34vault) pagination(endpoint string, params Value, emit Emit) ! {
	url := '${x.root}/api${endpoint}'

	mut skip := x.page_start * x.per_page
	params.set('CountTotal', false)
	params.set('Skip', skip)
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
		skip += x.per_page
		params.set('Skip', skip)
	}
}

struct Rule34vaultPost {
	Rule34vault
}

fn (mut x Rule34vaultPost) items() ! {
	booru.items(mut x)!
}

fn (mut x Rule34vaultPost) posts(emit Emit) ! {
	emit(x.fetch_post(x.group(0))!)!
}

struct Rule34vaultPlaylist {
	Rule34vault
}

fn (mut x Rule34vaultPlaylist) items() ! {
	booru.items(mut x)!
}

fn (mut x Rule34vaultPlaylist) metadata() !Value {
	return value.dict({
		'playlist_id': v(x.group(0))
	})
}

fn (mut x Rule34vaultPlaylist) posts(emit Emit) ! {
	endpoint := '/v2/post/search/playlist/' + x.group(0)
	x.pagination(endpoint, new_dict(), emit)!
}

struct Rule34vaultTag {
	Rule34vault
mut:
	tags_ []string
}

fn (mut x Rule34vaultTag) items() ! {
	booru.items(mut x)!
}

fn (mut x Rule34vaultTag) metadata() !Value {
	x.tags_ = text.unquote(x.group(0)).split('|')
	return value.dict({
		'search_tags': v(x.tags_.join(' '))
	})
}

fn (mut x Rule34vaultTag) posts(emit Emit) ! {
	endpoint := '/v2/post/search/root'
	params := value.dict({
		'includeTags': v(x.tags_.map(it.replace('_', ' ')))
	})
	x.pagination(endpoint, params, emit)!
}
