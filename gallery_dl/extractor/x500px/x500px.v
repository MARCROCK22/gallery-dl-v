// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://500px.com/
module x500px

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:web\.)?500px\.com'

// site is what the classes have in common.
const site = Class{
	category:       '500px'
	directory_fmt:  ['{category}', '{user[username]}', '{group[title]:?//}{group[id]:? (/)/}']
	filename_fmt:   '{num:?/ />02}{date:%Y-%m-%d} {title:?/ /}({id}).{extension}'
	archive_fmt:    '{id}'
	root:           'https://500px.com'
	cookies_domain: '.500px.com'
}

pub const classes = [
	Class{
		...site
		name:        '_500pxUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?!photo/|liked)(?:p/)?([^/?#]+)/?(?:\$|[?#])'
		example:     'https://500px.com/USER'
		new:         fn () Site {
			return &X500pxUser{}
		}
	},
	Class{
		...site
		name:          '_500pxGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{user[username]}', 'Galleries', '{gallery[name]} ({gallery[id]})']
		pattern:       base_pattern + '/gallery/([^/?#]+)'
		example:       'https://500px.com/gallery/ID'
		new:           fn () Site {
			return &X500pxGallery{}
		}
	},
	Class{
		...site
		name:        '_500pxGroupExtractor'
		subcategory: 'group'
		pattern:     base_pattern + '/photo-group/([^/?#]+)'
		example:     'https://500px.com/photo-group/1a2B3'
		new:         fn () Site {
			return &X500pxGroup{}
		}
	},
	Class{
		...site
		name:        '_500pxPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/(photo|video)/([^/?#]+)'
		example:     'https://500px.com/photo/1a2B3'
		new:         fn () Site {
			return &X500pxPost{}
		}
	},
]

// State is what upstream keeps in the class of its extractors.
@[heap]
struct State {
mut:
	warning bool = true
}

const state_ = &State{}

fn state() &State {
	return unsafe { state_ }
}

// X500px is the base of the 500px extractors.
struct X500px {
	extractor.Extractor
mut:
	headers Value
}

// PhotosSite is a site whose items() is photo_items().
interface PhotosSite {
	Site
mut:
	x500px() &X500px
	// photos emits all relevant photos, videos and photo groups.
	photos(emit Emit) !
}

fn (mut x X500px) x500px() &X500px {
	return unsafe { &x }
}

fn (mut x X500px) init() ! {
	x.headers = v({
		'x-500px-platform': 'Web'
	})

	mut name := 'x-500px-device-id-prod'
	if val := x.cookies.get(name, x.cookies_domain) {
		x.headers.set(name, val)
	} else {
		val := util.generate_uuid()
		x.headers.set(name, val)
		x.cookies.set(name, val, x.cookies_domain)
	}

	name = 'x-500px-csrf-token-prod'
	if val := x.cookies.get(name, x.cookies_domain) {
		x.headers.set(name, val)
	} else {
		val := util.generate_token(43)
		x.headers.set(name, val)
		x.cookies.set(name, val, x.cookies_domain)
	}

	mut shared := state()
	if shared.warning {
		if !x.cookies_check(['x-500px-access-token-prod']) {
			x.log.warning("no 'x-500px-access-token-prod' cookie set")
			x.log.warning('image dimensions restricted to 1024px')
		}
		shared.warning = false
	}
}

// photo_items is _500pxExtractor.items().
fn photo_items(mut s PhotosSite) ! {
	mut x := s.x500px()
	seen := new_dict()

	s.photos(fn [mut x, seen] (photo Value) ! {
		if !photo.is_dict() {
			return value.new_error('AttributeError', "'${photo.type_name()}' object has no attribute 'get'")
		}
		type_ := photo.get('__typename').str()
		if type_ == 'PhotoGroup' {
			x.group_items(photo, seen)!
		} else if !seen.has(photo.at('id')!.str()) {
			mut url := ''
			if type_ == 'Video' {
				url = photo.at('videoUrl')!.str()
				photo.set('type', 'video')
			} else {
				url = photo.at('urls', 'size_4k')!.str()
				photo.set('type', 'photo')
				photo.set('date_taken', dt.parse_iso(photo.at('takenAt')!))
			}

			photo.set('num', 0)
			photo.set('count', 1)
			photo.set('id_num', id_num(url)!)
			photo.set('date', dt.parse_iso(photo.at('uploadedAt')!))
			text.nameext_from_url(url, photo)
			x.yield_directory(photo)!
			x.yield_url(url, photo)!
		}
	})!
}

// group_items yields the photos of a photo group, and adds their IDs to `seen`.
fn (mut x X500px) group_items(group Value, seen Value) ! {
	variables := new_dict()
	variables.set('excludeNsfw', false)
	variables.set('groupId', group.at('id')!)
	photos := x.request_graphql('getPhotosByGroupId', variables)!
	if photos.is_none() {
		return value.new_error('TypeError', "object of type 'NoneType' has no len()")
	}

	data := new_dict()
	data.set('group', group)
	data.set('count', photos.len())
	data.set('user', group.at('uploader')!)
	group.delete('uploader')
	data.set('type', 'group')

	x.yield_directory(data)!
	for i, photo in photos.iter()! {
		seen.set(photo.at('id')!.str(), true)
		url := photo.at('urls', 'size_4k')!.str()
		photo.update(data)
		photo.set('num', i + 1)
		photo.set('type', 'photo')
		photo.set('id_num', id_num(url)!)
		photo.set('date', dt.parse_iso(photo.at('uploadedAt')!))
		photo.set('date_taken', dt.parse_iso(photo.at('takenAt')!))
		text.nameext_from_url(url, photo)
		x.yield_url(url, photo)!
	}
}

// id_num is the last directory of a URL.
fn id_num(url string) !string {
	parts := text.rsplit(url, '/', 2)
	return parts[1] or { return value.new_error('IndexError', 'list index out of range') }
}

fn (mut x X500px) request_graphql(opname string, variables Value) !Value {
	url := 'https://api-neo.500px.com/graphql'
	headers := x.headers.copy()
	headers.set('Accept', 'application/graphql-response+json,application/json;q=0.9')
	headers.set('content-type', 'application/json')
	library := v({
		'name':    '@apollo/client'
		'version': '4.1.6'
	})
	body := value.dict({
		'operationName': v(opname)
		'variables':     variables
		'extensions':    value.dict({
			'clientLibrary': library
		})
		'query':         v(graphql[opname])
	})
	x.log.debug('${opname}\n${variables}')
	data := x.request_json(url, method: 'POST', headers: headers, json: body)!.at('data')!
	if data.is_none() {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'popitem'")
	}
	if data.len() == 0 {
		return value.new_error('KeyError', "'popitem(): dictionary is empty'")
	}
	return data.values().last()
}

fn (mut x X500px) pagination(opname string, variables Value, emit Emit) ! {
	for {
		data := x.request_graphql(opname, variables)!

		if data.is_list() {
			for item in data.arr() {
				emit(item)!
			}
			// upstream's bug: it looks for the 'pageInfo' of a list, too
			return value.new_error('AttributeError', "'list' object has no attribute 'get'")
		}
		for edge in data.at('edges')!.iter()! {
			emit(edge.at('node')!)!
		}

		info := data.get('pageInfo')
		if !info.get('hasNextPage').truthy() {
			break
		}
		variables.set('after', info.at('endCursor')!)
	}
}

// X500pxUser is for photos from a user's photostream on 500px.com
struct X500pxUser {
	X500px
}

fn (mut x X500pxUser) items() ! {
	photo_items(mut x)!
}

fn (mut x X500pxUser) photos(emit Emit) ! {
	user := x.request_graphql('getUserProfile', v({
		'username': x.group(0)
	}))!
	x.kwdict.set('user', user)

	variables := value.dict({
		'sort':          v('CREATED_AT_DESC')
		'first':         v(20)
		'resourceTypes': value.tuple([v('PHOTO'), v('PHOTO_GROUP'), v('VIDEO')])
		'excludeNsfw':   v(false)
	})
	variables.set('userId', user.at('id')!)

	x.pagination('pageResources', variables, emit)!
}

// X500pxGallery is for photo galleries on 500px.com
struct X500pxGallery {
	X500px
}

fn (mut x X500pxGallery) items() ! {
	photo_items(mut x)!
}

fn (mut x X500pxGallery) photos(emit Emit) ! {
	gallery := x.request_graphql('GetGalleryById', v({
		'id': x.group(0)
	}))!
	x.kwdict.set('gallery', gallery)
	username := new_dict()
	username.set('username', gallery.at('creator', 'username')!)
	x.kwdict.set('user', x.request_graphql('getUserProfile', username)!)

	variables := new_dict()
	variables.set('first', 20)
	variables.set('galleryId', gallery.at('id')!)

	x.pagination('PageGalleryItems', variables, emit)!
}

// X500pxGroup is for photo groups
struct X500pxGroup {
	X500px
}

fn (mut x X500pxGroup) items() ! {
	photo_items(mut x)!
}

fn (mut x X500pxGroup) photos(emit Emit) ! {
	group := x.request_graphql('getPhotoGroupById', v({
		'id': x.group(0)
	}))!
	x.kwdict.set('group', group)
	emit(group)!
}

// X500pxPost is for individual posts from 500px.com
struct X500pxPost {
	X500px
}

fn (mut x X500pxPost) setup() ! {
	x.set_category(x.cls.category, x.group(0))
}

fn (mut x X500pxPost) items() ! {
	photo_items(mut x)!
}

fn (mut x X500pxPost) photos(emit Emit) ! {
	opname := if x.group(0) == 'photo' { 'getPhotoById' } else { 'getVideoById' }
	photo := x.request_graphql(opname, v({
		'id': x.group(1)
	}))!
	if photo.is_none() {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'pop'")
	}
	uploader := photo.at('uploader')!
	photo.delete('uploader')
	photo.set('user', uploader)
	emit(photo)!
}
