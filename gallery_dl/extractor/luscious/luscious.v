// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://members.luscious.net/
module luscious

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_list, v }

// site is what the classes have in common.
const site = Class{
	category:       'luscious'
	root:           'https://members.luscious.net'
	cookies_domain: '.luscious.net'
}

pub const classes = [
	Class{
		...site
		name:          'LusciousAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album[id]} {album[title]}']
		filename_fmt:  '{category}_{album[id]}_{num:>03}.{extension}'
		archive_fmt:   '{album[id]}_{id}'
		pattern:       r'(?:https?://)?(?:www\.|members\.)?luscious\.net/(?:albums|pictures/(?:c/[^/?#]+/)?album)/(?:[^/?#]*_)?(\d+)'
		example:       'https://luscious.net/albums/TITLE_12345/'
		new:           fn () Site {
			return &LusciousAlbum{}
		}
	},
	Class{
		...site
		name:        'LusciousSearchExtractor'
		subcategory: 'search'
		pattern:     r'(?:https?://)?(?:www\.|members\.)?luscious\.net/albums/list(?:/([^?#]+))?/?(?:\?([^#]+))?'
		example:     'https://luscious.net/albums/list/?tagged=TAG'
		new:         fn () Site {
			return &LusciousSearch{}
		}
	},
]

// Luscious is the base of the luscious extractors.
struct Luscious {
	extractor.Extractor
}

fn (mut x Luscious) request_graphql(opname string, variables Value) !Value {
	data := value.dict({
		'id':            v(1)
		'operationName': v(opname)
		'query':         v(graphql[opname])
		'variables':     variables
	})
	response := x.request('${x.root}/graphql/nobatch/?operationName=${opname}',
		method: 'POST'
		json:   data
		fatal:  .no
	)!

	if response.status >= 400 {
		x.log.debug('Server response: ${response.text()}')
		return exception.abort("GraphQL query failed ('${response.status} ${response.reason}')")
	}

	return response.json()!.at('data')!
}

// LusciousAlbum is for image albums from luscious.net
struct LusciousAlbum {
	Luscious
mut:
	album_id string
	gif      bool
	num      int
}

fn (mut x LusciousAlbum) init() ! {
	x.album_id = x.group(0)
	x.gif = x.config('gif', v(false)).truthy()
}

fn (mut x LusciousAlbum) items() ! {
	album := x.metadata()!
	x.yield_directory(value.dict({
		'album': album
	}))!
	x.images(fn [mut x, album] (image Value) ! {
		x.num++
		num := x.num
		image.set('num', num)
		image.set('album', album)

		mut thumbnail := v('')
		if image.has('thumbnails') {
			thumbnail = first_url(image.pop('thumbnails')) or {
				if value.error_name(err) !in ['IndexError', 'KeyError'] {
					return err
				}
				v('')
			}
		}
		image.set('thumbnail', thumbnail)

		image.set('tags', values_of(image.at('tags')!, 'text')!)
		image.set('date', dt.parse_ts(image.at('created')!))
		image.set('id', text.parse_int(image.at('id')!))

		original := image.at('url_to_original')!
		video := image.at('url_to_video')!
		file := if x.gif { original.or_(video) } else { video.or_(original) }
		url := file.or_(thumbnail).str()

		x.yield_url(url, text.nameext_from_url(url, image))!
	})!
}

fn first_url(thumbnails Value) !Value {
	return thumbnails.idx(0)!.at('url')!
}

// values_of is `[item[key] for item in items]`.
fn values_of(items Value, key string) !Value {
	values := new_list()
	for item in items.iter()! {
		values.push(item.at(key)!)
	}
	return values
}

fn (mut x LusciousAlbum) metadata() !Value {
	variables := v({
		'id': x.album_id
	})

	album := x.request_graphql('AlbumGet', variables)!.at('album', 'get')!
	if album.has('errors') {
		return exception.not_found('album')
	}

	album.set('audiences', values_of(album.at('audiences')!, 'title')!)
	album.set('genres', values_of(album.at('genres')!, 'title')!)
	album.set('tags', values_of(album.at('tags')!, 'text')!)

	album.set('cover', album.at('cover', 'url')!)
	album.set('content', album.at('content', 'title')!)
	album.set('language', album.at('language', 'title')!.as_str('partition')!.all_before(' '))
	album.set('created_by', album.at('created_by', 'display_name')!)

	album.set('id', text.parse_int(album.at('id')!))
	album.set('date', dt.parse_ts(album.at('created')!))

	return album
}

fn (mut x LusciousAlbum) images(emit Emit) ! {
	mut pnum := 1
	filter := v({
		'name':  'album_id'
		'value': x.album_id
	})
	input := value.dict({
		'filters': v([filter])
		'display': v('position')
		'page':    v(pnum)
	})
	variables := value.dict({
		'input': input
	})

	for {
		data := x.request_graphql('AlbumListOwnPictures', variables)!
		for image in data.at('picture', 'list', 'items')!.iter()! {
			emit(image)!
		}

		if !data.at('picture', 'list', 'info', 'has_next_page')!.truthy() {
			return
		}
		pnum++
		input.set('page', pnum)
	}
}

// LusciousSearch is for album searches on luscious.net
struct LusciousSearch {
	Luscious
}

fn (mut x LusciousSearch) items() ! {
	query := text.parse_query(x.group(0))
	display := query.get_or('display', 'date_newest')
	query.delete('display')
	mut pnum := text.parse_int(query.pop('page'), 1)

	filters := new_list()
	for name, val in query.items() {
		filters.push(value.dict({
			'name':  v(name)
			'value': val
		}))
	}
	input := value.dict({
		'display': display
		'filters': filters
		'page':    v(pnum)
	})
	variables := value.dict({
		'input': input
	})

	for {
		data := x.request_graphql('AlbumListWithPeek', variables)!

		for album in data.at('album', 'list', 'items')!.iter()! {
			url := x.root + album.at('url')!.to_str()!
			album.set('url', url)
			album.set('_extractor', 'LusciousAlbumExtractor')
			x.yield_queue(url, album)!
		}

		if !data.at('album', 'list', 'info', 'has_next_page')!.truthy() {
			return
		}
		pnum++
		input.set('page', pnum)
	}
}
