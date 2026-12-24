// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://audiochan.com/
module audiochan

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?audiochan\.com'

// site is what the classes have in common.
const site = Class{
	category:      'audiochan'
	directory_fmt: ['{category}', '{user[display_name]}']
	filename_fmt:  '{title} ({slug}).{extension}'
	archive_fmt:   '{audioFile[id]}'
	root:          'https://audiochan.com'
}

pub const classes = [
	Class{
		...site
		name:        'AudiochanAudioExtractor'
		subcategory: 'audio'
		pattern:     base_pattern + '/a/([^/?#]+)'
		example:     'https://audiochan.com/a/SLUG'
		new:         fn () Site {
			return &AudiochanAudio{}
		}
	},
	Class{
		...site
		name:        'AudiochanUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/u/([^/?#]+)'
		example:     'https://audiochan.com/u/USER'
		new:         fn () Site {
			return &AudiochanUser{}
		}
	},
	Class{
		...site
		name:        'AudiochanCollectionExtractor'
		subcategory: 'collection'
		pattern:     base_pattern + '/c/([^/?#]+)'
		example:     'https://audiochan.com/c/SLUG'
		new:         fn () Site {
			return &AudiochanCollection{}
		}
	},
	Class{
		...site
		name:        'AudiochanSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search/?\?([^#]+)'
		example:     'https://audiochan.com/search?q=QUERY'
		new:         fn () Site {
			return &AudiochanSearch{}
		}
	},
]

const root_api = 'https://api.audiochan.com'

struct Audiochan {
	extractor.Extractor
mut:
	user        bool // whether the user of a post is that of its credits
	headers_api map[string]string
	headers_dl  Value
}

// AudiochanSite is a site whose items() is post_items().
interface AudiochanSite {
	Site
mut:
	audiochan() &Audiochan
	posts(emit Emit) !
}

fn (mut x Audiochan) audiochan() &Audiochan {
	return unsafe { &x }
}

fn (mut x Audiochan) init() ! {
	x.user = false
	x.headers_api = {
		'content-type': 'application/json'
	}
	x.headers_dl = v({
		'Accept':          'audio/webm,audio/ogg,audio/wav,audio/*;q=0.9,application/ogg;q=0.7,video/*;q=0.6,*/*;q=0.5'
		'Sec-Fetch-Dest':  'audio'
		'Sec-Fetch-Mode':  'no-cors'
		'Sec-Fetch-Site':  'same-site'
		'Accept-Encoding': 'identity'
	})
}

// post_items is AudiochanExtractor.items().
fn post_items(mut s AudiochanSite) ! {
	mut x := s.audiochan()
	s.posts(fn [mut x] (post Value) ! {
		post.set('date', dt.parse_iso(post.at('created_at')!))
		post.set('date_updated', dt.parse_iso(post.at('updated_at')!))

		file := post.get('audioFile')
		if file.truthy() {
			post.set('_http_headers', x.headers_dl)
			texts := new_list()
			extract_description(post.at('description')!, texts)!
			post.set('description', texts)
		} else {
			post.set('description', if post.has('teaser') { post.pop('teaser') } else { v('') })
		}

		tags := new_list()
		for t in post.at('tags')!.iter()! {
			tag := if has_key(t, 'tag')! { t.at('tag')! } else { t }
			tags.push('${tag.at('category')!}:${tag.at('name')!}')
		}
		post.set('tags', tags)

		if x.user {
			for credit in post.at('credits')!.iter()! {
				user := credit.get('user')
				if user.truthy() {
					post.set('user', user)
					break
				}
			}
		}

		x.yield_directory(post)!
		if file.truthy() {
			text.nameext_from_name(file.at('filename')!.str(), post)
			x.yield_url(x.extract_url(post)!, post)!
		}
	})!
}

fn (mut x Audiochan) request_api(endpoint string, params Value) !Value {
	url := root_api + endpoint
	return x.request_json(url, params: params, headers: x.headers_api)!
}

// pagination emits the 'data' of all pages, which is in `key` if that is not ''.
fn (mut x Audiochan) pagination(endpoint string, params Value, key string, emit Emit) ! {
	mut num := 1
	params.set('page', num)
	params.set('limit', '12')

	for {
		mut data := x.request_api(endpoint, params)!
		if key != '' {
			data = data.at(key)!
		}

		for post in data.at('data')!.iter()! {
			emit(post)!
		}

		if !data.at('has_more')!.truthy() {
			break
		}

		pagination := data.at('meta', 'pagination') or { break }
		if !pagination.is_dict() {
			break
		}
		cursor := pagination.get('next_cursor')
		if cursor.truthy() {
			params.set('cursor', cursor)
			params.delete('page')
		} else if params.has('page') {
			num++
			params.set('page', num)
		} else {
			break
		}
	}
}

fn (mut x Audiochan) extract_url(post Value) !string {
	file := post.at('audioFile')!
	url := file.get('url')
	if url.truthy() {
		return url.str()
	}

	base := '${root_api}/audios/${post.at('id')!}'
	source_id := file.get('source_audio_file_id')
	data := value.dict({
		'file_id': if source_id.truthy() { source_id } else { file.at('id')! }
	})
	data.set('play_intent', x.request_json(base + '/play-intent',
		method:  'POST'
		headers: x.headers_api
		json:    data
	)!.at('play_intent')!)
	return x.request_json(base + '/stream-url',
		method:  'POST'
		headers: x.headers_api
		json:    data
	)!.at('url')!.str()
}

// extract_description adds all texts of a description to the list `texts`.
fn extract_description(description Value, texts Value) ! {
	if has_key(description, 'text')! {
		texts.push(description.at('text')!)
	} else if has_key(description, 'content')! {
		for desc in description.at('content')!.iter()! {
			extract_description(desc, texts)!
		}
	}
}

// has_key is `key in x`.
fn has_key(x Value, key string) !bool {
	if x.is_none() || x.is_number() || x.is_bool() {
		return value.new_error('TypeError', "argument of type '${x.type_name()}' is not iterable")
	}
	return x.contains(key)
}

struct AudiochanAudio {
	Audiochan
}

fn (mut x AudiochanAudio) items() ! {
	post_items(mut x)!
}

fn (mut x AudiochanAudio) posts(emit Emit) ! {
	x.user = true
	emit(x.request_api('/audios/slug/' + x.group(0), value.none_)!)!
}

struct AudiochanUser {
	Audiochan
}

fn (mut x AudiochanUser) items() ! {
	post_items(mut x)!
}

fn (mut x AudiochanUser) posts(emit Emit) ! {
	endpoint := '/users/' + x.group(0)
	x.kwdict.set('user', x.request_api(endpoint, value.none_)!.at('data')!)

	params := value.dict({
		'type':         v('all')
		'content_mode': v('all')
		'sort':         v('new')
	})
	x.pagination(endpoint + '/content', params, '', emit)!
}

struct AudiochanCollection {
	Audiochan
}

fn (mut x AudiochanCollection) items() ! {
	post_items(mut x)!
}

fn (mut x AudiochanCollection) posts(emit Emit) ! {
	slug := x.group(0)
	col := x.request_api('/playlists/' + slug, value.none_)!
	x.kwdict.set('collection', col)
	col.delete('audios')
	col.delete('items')

	x.pagination('/playlists/slug/${slug}/audios', new_dict(), '', emit)!
}

struct AudiochanSearch {
	Audiochan
}

fn (mut x AudiochanSearch) items() ! {
	post_items(mut x)!
}

fn (mut x AudiochanSearch) posts(emit Emit) ! {
	x.user = true

	params := text.parse_query(x.group(0))
	type_ := if params.has('tab') { params.pop('tab').str() } else { 'audios' }
	params.setdefault('type', type_)
	params.setdefault('sort', 'new')
	params.set('count_mode', 'none')

	x.kwdict.set('search_tags', params.get('q'))
	x.pagination('/search', params, type_, emit)!
}
