// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://500px.com/
module x500px

import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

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
		new:         extractor.unported
	},
	Class{
		...site
		name:        '_500pxPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/(photo|video)/([^/?#]+)'
		example:     'https://500px.com/photo/1a2B3'
		new:         extractor.unported
	},
]

// X500px is the base of the 500px extractors.
struct X500px {
	extractor.Extractor
}

// PhotosSite is a site whose items() is photo_items().
interface PhotosSite {
	Site
mut:
	// metadata returns general metadata.
	metadata() !Value
	// photos emits all relevant photos.
	photos(emit Emit) !
}

// photo_items is _500pxExtractor.items().
fn photo_items(mut s PhotosSite) ! {
	mut x := s.base()
	data := s.metadata()!

	s.photos(fn [mut x, data] (photo Value) ! {
		url := photo.at('images')!.idx(-1)!.at('url')!.str()
		photo.set('extension', photo.at('image_format')!)
		if data.truthy() {
			photo.update(data)
		}
		x.yield_directory(photo)!
		x.yield_url(url, photo)!
	})!
}

fn (mut x X500px) metadata() !Value {
	return value.none_
}

// extend emits photos with additional metadata and higher resolution URLs.
fn (mut x X500px) extend(edges Value, emit Emit) ! {
	mut ids := []string{}
	for edge in edges.iter()! {
		ids << edge.at('node', 'legacyId')!.str()
	}

	url := 'https://api.500px.com/v1/photos'
	params := value.dict({
		'expanded_user_info':     v('true')
		'include_tags':           v('true')
		'include_geo':            v('true')
		'include_equipment_info': v('true')
		'vendor_photos':          v('true')
		'include_licensing':      v('true')
		'include_releases':       v('true')
		'liked_by':               v('1')
		'following_sample':       v('100')
		'image_size':             v('4096')
		'ids':                    v(ids.join(','))
	})

	photos := x.request_api(url, params)!.at('photos')!
	mut list := []Value{}
	for pid in ids {
		if photos.contains(pid) {
			list << photos.at(pid)!
		} else {
			x.log.warning('Unable to fetch photo ${pid}')
		}
	}
	for photo in list {
		emit(photo)!
	}
}

fn (mut x X500px) request_api(url string, params Value) !Value {
	mut headers := http.new_headers({
		'Origin': x.root
	})
	x.set_csrf_token(mut headers)
	return x.request_json(url, headers: headers, params: params)!
}

fn (mut x X500px) request_graphql(opname string, variables Value) !Value {
	url := 'https://api.500px.com/graphql'
	mut headers := http.Headers{}
	x.set_csrf_token(mut headers)
	data := value.dict({
		'operationName': v(opname)
		'variables':     v(util.json_dumps(variables))
		'query':         v(graphql[opname])
	})
	return x.request_json(url, method: 'POST', headers: headers, json: data)!.at('data')!
}

fn (x &X500px) set_csrf_token(mut headers http.Headers) {
	if token := x.cookies.get('x-csrf-token', '.500px.com') {
		headers.set('x-csrf-token', token)
	} else {
		headers.set_none('x-csrf-token')
	}
}

// X500pxUser is for the photos of a user's photostream.
struct X500pxUser {
	X500px
}

fn (mut x X500pxUser) items() ! {
	photo_items(mut x)!
}

fn (mut x X500pxUser) photos(emit Emit) ! {
	variables := value.dict({
		'username': v(x.group(0))
		'pageSize': v(20)
	})
	mut photos := x.request_graphql('OtherPhotosQuery', variables)!.at('user', 'photos')!

	for {
		x.extend(photos.at('edges')!, emit)!

		if !photos.at('pageInfo', 'hasNextPage')!.truthy() {
			return
		}

		variables.set('cursor', photos.at('pageInfo', 'endCursor')!)
		photos = x.request_graphql('OtherPhotosPaginationContainerQuery', variables)!.at('userByUsername',
			'photos')!
	}
}

// X500pxGallery is for photo galleries.
struct X500pxGallery {
	X500px
mut:
	user_id string
	photos_ Value
}

fn (mut x X500pxGallery) items() ! {
	photo_items(mut x)!
}

fn (mut x X500pxGallery) metadata() !Value {
	user := x.request_graphql('ProfileRendererQuery', value.dict({
		'username': v(x.group(0))
	}))!.at('profile')!
	x.user_id = user.at('legacyId')!.str()

	variables := value.dict({
		'galleryOwnerLegacyId': v(x.user_id)
		'ownerLegacyId':        v(x.user_id)
		'slug':                 v(x.group(1))
		'token':                value.none_
		'pageSize':             v(20)
	})
	gallery := x.request_graphql('GalleriesDetailQueryRendererQuery', variables)!.at('gallery')!

	x.photos_ = gallery.at('photos')!
	gallery.delete('photos')
	return value.dict({
		'gallery': gallery
		'user':    user
	})
}

fn (mut x X500pxGallery) photos(emit Emit) ! {
	mut photos := x.photos_
	variables := value.dict({
		'ownerLegacyId': v(x.user_id)
		'slug':          v(x.group(1))
		'token':         value.none_
		'pageSize':      v(20)
	})

	for {
		x.extend(photos.at('edges')!, emit)!

		if !photos.at('pageInfo', 'hasNextPage')!.truthy() {
			return
		}

		variables.set('cursor', photos.at('pageInfo', 'endCursor')!)
		photos = x.request_graphql('GalleriesDetailPaginationContainerQuery', variables)!.at('galleryByOwnerIdAndSlugOrToken',
			'photos')!
	}
}

// X500pxFavorite is for favorite photos.
struct X500pxFavorite {
	X500px
}

fn (mut x X500pxFavorite) items() ! {
	photo_items(mut x)!
}

fn (mut x X500pxFavorite) photos(emit Emit) ! {
	variables := value.dict({
		'pageSize': v(20)
	})
	mut photos := x.request_graphql('LikedPhotosQueryRendererQuery', variables)!.at('likedPhotos')!

	for {
		x.extend(photos.at('edges')!, emit)!

		if !photos.at('pageInfo', 'hasNextPage')!.truthy() {
			return
		}

		variables.set('cursor', photos.at('pageInfo', 'endCursor')!)
		photos = x.request_graphql('LikedPhotosPaginationContainerQuery', variables)!.at('likedPhotos')!
	}
}

// X500pxImage is for individual images.
struct X500pxImage {
	X500px
}

fn (mut x X500pxImage) items() ! {
	photo_items(mut x)!
}

fn (mut x X500pxImage) photos(emit Emit) ! {
	edge := value.dict({
		'node': value.dict({
			'legacyId': v(x.group(0))
		})
	})
	x.extend(v([edge]), emit)!
}
