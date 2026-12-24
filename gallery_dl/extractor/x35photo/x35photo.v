// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://35photo.pro/
module x35photo

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category:     '35photo'
	filename_fmt: '{id}{title:?_//}_{num:>02}.{extension}'
	root:         'https://35photo.pro'
}

pub const classes = [
	Class{
		...site
		name:          '_35photoUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user}']
		archive_fmt:   '{id}_{num}'
		pattern:       r'(?:https?://)?(?:[a-z]+\.)?35photo\.pro/(?!photo_|genre_|tags/|rating/)([^/?#]+)'
		example:       'https://35photo.pro/USER'
		new:           fn () Site {
			return &X35photoUser{}
		}
	},
	Class{
		...site
		name:          '_35photoTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', 'Tags', '{search_tag}']
		archive_fmt:   't{search_tag}_{id}_{num}'
		pattern:       r'(?:https?://)?(?:[a-z]+\.)?35photo\.pro/tags/([^/?#]+)'
		example:       'https://35photo.pro/tags/TAG/'
		new:           fn () Site {
			return &X35photoTag{}
		}
	},
	Class{
		...site
		name:          '_35photoGenreExtractor'
		subcategory:   'genre'
		directory_fmt: ['{category}', 'Genre', '{genre}']
		archive_fmt:   'g{genre_id}_{id}_{num}'
		pattern:       r'(?:https?://)?(?:[a-z]+\.)?35photo\.pro/genre_(\d+)(/new/)?'
		example:       'https://35photo.pro/genre_12345/'
		new:           fn () Site {
			return &X35photoGenre{}
		}
	},
	Class{
		...site
		name:          '_35photoImageExtractor'
		subcategory:   'image'
		directory_fmt: ['{category}', '{user}']
		archive_fmt:   '{id}_{num}'
		pattern:       r'(?:https?://)?(?:[a-z]+\.)?35photo\.pro/photo_(\d+)'
		example:       'https://35photo.pro/photo_12345/'
		new:           fn () Site {
			return &X35photoImage{}
		}
	},
]

// X35photo is the base of the 35photo extractors.
struct X35photo {
	extractor.Extractor
mut:
	first bool = true // whether there was no photo yet
}

// PhotosSite is a site whose items() is photo_items().
interface PhotosSite {
	Site
mut:
	x35photo() &X35photo
	// metadata returns general metadata.
	metadata() !Value
	// photos emits all relevant photo IDs.
	photos(emit Emit) !
}

fn (mut x X35photo) x35photo() &X35photo {
	return unsafe { &x }
}

// photo_items is _35photoExtractor.items().
fn photo_items(mut s PhotosSite) ! {
	mut x := s.x35photo()
	x.first = true
	data := s.metadata()!

	s.photos(fn [mut x, data] (photo_id Value) ! {
		x.photo_data(photo_id.str(), fn [mut x, data] (photo Value) ! {
			photo.update(data)
			url := photo.at('url')!.str()
			if x.first {
				x.first = false
				x.yield_directory(photo)!
			}
			x.yield_url(url, text.nameext_from_url(url, photo))!
		})!
	})!
}

fn (mut x X35photo) metadata() !Value {
	return value.new_dict()
}

fn (mut x X35photo) pagination(params Value, extra_ids []string, emit Emit) ! {
	url := 'https://35photo.pro/show_block.php'
	headers := {
		'X-Requested-With': 'XMLHttpRequest'
	}
	params.set('type', 'getNextPageData')

	if !params.has('lastId') {
		params.set('lastId', '999999999')
	}
	for photo_id in extra_ids {
		emit(v(photo_id))!
	}
	for params.at('lastId')!.truthy() {
		data := x.request_json(url, headers: headers, params: params)!
		for photo_id in photo_ids(data.at('data')!) {
			emit(v(photo_id))!
		}
		params.set('lastId', data.at('lastId')!)
	}
}

fn (mut x X35photo) photo_data(photo_id string, emit Emit) ! {
	params := value.dict({
		'method':  v('photo.getData')
		'photoId': v(photo_id)
	})
	response := x.request_json('https://api.35photo.pro/', params: params)!

	data := response.at('data', photo_id) or {
		if value.error_name(err) !in ['KeyError', 'TypeError'] {
			return err
		}
		x.status |= 1
		x.log.debug('Server response: ${response}')
		if !response.is_dict() {
			return value.new_error('AttributeError', "'${response.type_name()}' object has no attribute 'get'")
		}
		code := response.get('response')
		data := response.get('data')
		msg := if code == v(403) && !data.truthy() {
			'"18+ Content. To view this photo, sign in and turn off the adult content filter ' +
				'in your account settings."'
		} else if code == v(400) && data == v('') {
			'Photo not found'
		} else {
			'Failed to retrieve photo data'
		}
		x.log.warning('${photo_id}: ${msg}')
		return
	}

	info := value.dict({
		'url':         data.at('src')!
		'id':          data.at('photo_id')!
		'title':       data.at('photo_name')!
		'description': data.at('photo_desc')!
		'tags':        data.at('tags')!.or_(value.new_list())
		'views':       data.at('photo_see')!
		'favorites':   data.at('photo_fav')!
		'score':       data.at('photo_rating')!
		'type':        data.at('photo_type')!
		'date':        data.at('timeAdd')!
		'user':        data.at('user_login')!
		'user_id':     data.at('user_id')!
		'user_name':   data.at('user_name')!
	})

	if data.has('series') {
		for i, photo in data.at('series')!.iter()! {
			info.set('num', i + 1)
			info.set('url', photo.at('src')!)
			info.set('id_series', text.parse_int(photo.at('id')!))
			info.set('title_series', photo.at('title')!.or_(v('')))
			emit(info.copy())!
		}
	} else {
		info.set('num', 1)
		emit(info)!
	}
}

// photo_ids extracts unique photo IDs and returns them as sorted list.
fn photo_ids(page Value) []string {
	// searching for photo-id="..." doesn't always work (see unit tests)
	if !page.truthy() {
		return []
	}
	mut ids := []string{}
	for photo_id in text.extract_iter(page.str(), '/photo_', '/') {
		if photo_id !in ids {
			ids << photo_id
		}
	}
	ids.sort_with_compare(fn (a &string, b &string) int {
		x, y := text.parse_int(*a), text.parse_int(*b)
		return if x > y {
			-1
		} else if x < y {
			1
		} else {
			0
		}
	})
	return ids
}

// X35photoUser is for all images of a user.
struct X35photoUser {
	X35photo
mut:
	user_id i64
}

fn (mut x X35photoUser) items() ! {
	photo_items(mut x)!
}

fn (mut x X35photoUser) metadata() !Value {
	user := x.group(0)
	url := '${x.root}/${user}/'
	page := x.request(url)!.text()
	x.user_id = text.parse_int(text.extr(page, '/user_', '.xml'))
	return value.dict({
		'user':    v(user)
		'user_id': v(x.user_id)
	})
}

fn (mut x X35photoUser) photos(emit Emit) ! {
	x.pagination(value.dict({
		'page':    v('photoUser')
		'user_id': v(x.user_id)
	}), [], emit)!
}

// X35photoTag is for all photos from a tag listing.
struct X35photoTag {
	X35photo
}

fn (mut x X35photoTag) items() ! {
	photo_items(mut x)!
}

fn (mut x X35photoTag) metadata() !Value {
	return value.dict({
		'search_tag': v(text.lower(text.unquote(x.group(0))))
	})
}

fn (mut x X35photoTag) photos(emit Emit) ! {
	mut num := 1

	for {
		url := '${x.root}/tags/${x.group(0)}/list_${num}/'
		page := x.request(url)!.text()
		mut prev := ?string(none)

		for photo_id in text.extract_iter(page, '35photo.pro/photo_', '/') {
			if prev == none || photo_id != prev {
				prev = photo_id
				emit(v(photo_id))!
			}
		}

		if (prev or { '' }) == '' {
			return
		}
		num++
	}
}

// X35photoGenre is for images of a specific genre.
struct X35photoGenre {
	X35photo
mut:
	photo_ids []string
}

fn (mut x X35photoGenre) items() ! {
	photo_items(mut x)!
}

fn (mut x X35photoGenre) metadata() !Value {
	genre_id := x.group(0)
	url := '${x.root}/genre_${genre_id}' + if x.has_group(1) { x.group(1) } else { '/' }
	page := x.request(url)!.text()
	x.photo_ids = photo_ids(v(text.extr(page, ' class="photo', '\n')))
	return value.dict({
		'genre':    v(text.extr(page, ' genre - ', '. '))
		'genre_id': v(text.parse_int(genre_id))
	})
}

fn (mut x X35photoGenre) photos(emit Emit) ! {
	if x.photo_ids.len == 0 {
		return
	}
	x.pagination(value.dict({
		'page':         v('genre')
		'community_id': v(x.group(0))
		'photo_rating': v(if x.has_group(1) { '0' } else { '50' })
		'lastId':       v(x.photo_ids.last())
	}), x.photo_ids, emit)!
}

// X35photoImage is for individual images.
struct X35photoImage {
	X35photo
}

fn (mut x X35photoImage) items() ! {
	photo_items(mut x)!
}

fn (mut x X35photoImage) photos(emit Emit) ! {
	emit(v(x.group(0)))!
}
