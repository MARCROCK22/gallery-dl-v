// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://vsco.co/
module vsco

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.unicodedata
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?vsco\.co'

// site is what the classes have in common.
const site = Class{
	tls12:         false
	category:      'vsco'
	directory_fmt: ['{category}', '{user}']
	filename_fmt:  '{id}.{extension}'
	archive_fmt:   '{id}'
	root:          'https://vsco.co'
	browser:       'firefox'
}

pub const classes = [
	Class{
		...site
		name:        'VscoUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + '/([^/?#]+)/?\$'
		example:     'https://vsco.co/USER'
		new:         fn () Site {
			return &VscoUser{}
		}
	},
	Class{
		...site
		name:        'VscoGalleryExtractor'
		subcategory: 'gallery'
		pattern:     base_pattern + '/([^/?#]+)/(?:gallery|images)'
		example:     'https://vsco.co/USER/gallery'
		new:         fn () Site {
			return &VscoGallery{}
		}
	},
	Class{
		...site
		name:          'VscoCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{user}', 'collection']
		archive_fmt:   'c_{user}_{id}'
		pattern:       base_pattern + '/([^/?#]+)/collection'
		example:       'https://vsco.co/USER/collection/1'
		new:           fn () Site {
			return &VscoCollection{}
		}
	},
	Class{
		...site
		name:          'VscoSpaceExtractor'
		subcategory:   'space'
		directory_fmt: ['{category}', 'space', '{user}']
		archive_fmt:   's_{user}_{id}'
		pattern:       base_pattern + '/spaces/([^/?#]+)'
		example:       'https://vsco.co/spaces/a1b2c3d4e5f'
		new:           fn () Site {
			return &VscoSpace{}
		}
	},
	Class{
		...site
		name:        'VscoSpacesExtractor'
		subcategory: 'spaces'
		pattern:     base_pattern + '/([^/?#]+)/spaces'
		example:     'https://vsco.co/USER/spaces'
		new:         fn () Site {
			return &VscoSpaces{}
		}
	},
	Class{
		...site
		name:        'VscoAvatarExtractor'
		subcategory: 'avatar'
		pattern:     base_pattern + '/([^/?#]+)/avatar'
		example:     'https://vsco.co/USER/avatar'
		new:         fn () Site {
			return &VscoAvatar{}
		}
	},
	Class{
		...site
		name:        'VscoImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + '/([^/?#]+)/media/([0-9a-fA-F]+)'
		example:     'https://vsco.co/USER/media/0123456789abcdef'
		new:         fn () Site {
			return &VscoImage{}
		}
	},
	Class{
		...site
		name:        'VscoVideoExtractor'
		subcategory: 'video'
		pattern:     base_pattern + '/([^/?#]+)/video/([^/?#]+)'
		example:     'https://vsco.co/USER/video/012345678-9abc-def0'
		new:         fn () Site {
			return &VscoVideo{}
		}
	},
]

// Vsco is the base of the vsco extractors.
struct Vsco {
	extractor.Extractor
mut:
	user string
	tkn  Value
}

// ImageSite is a site whose items() is image_items().
interface ImageSite {
	Site
mut:
	// images emits all relevant image objects.
	images(emit Emit) !
}

fn (mut x Vsco) setup() ! {
	x.user = text.lower(x.group(0))
}

// image_items is items() with the images() of a class.
fn (mut x Vsco) image_items(mut s ImageSite) ! {
	videos := x.config('videos', v(true)).truthy()
	x.yield_directory(v({
		'user': x.user
	}))!
	s.images(fn [mut x, videos] (img Value) ! {
		if !img.truthy() {
			return
		} else if img.has('playback_url') {
			transform_video(img)!
		} else if !img.has('responsive_url') {
			return
		}

		mut url := ''
		if img.at('is_video')!.truthy() {
			if !videos {
				return
			}
			url = text.ensure_http_scheme(img.at('video_url')!.or_(v('')).str())
		} else {
			responsive_url := img.at('responsive_url')!.as_str('partition')!
			_, _, base := text.partition(responsive_url, '/')
			cdn, _, path := text.partition(base, '/')
			if cdn.starts_with('aws') {
				url = 'https://image-${cdn}.vsco.co/${path}'
			} else if is_decimal(cdn) {
				url = 'https://image.vsco.co/' + base
			} else if responsive_url.starts_with('http') {
				url = responsive_url
			} else {
				url = 'https://' + responsive_url
			}
		}

		mut tags := []Value{}
		if img.get('tags').truthy() {
			for tag in img.get('tags').iter()! {
				tags << tag.at('text')!
			}
		}
		upload_date := img.at('upload_date')!
		if !upload_date.is_number() {
			return value.new_error('TypeError', "unsupported operand type(s) for /: '${upload_date.type_name()}' and 'int'")
		}
		data := text.nameext_from_url(url, value.dict({
			'id':          img.at('_id')!
			'user':        v(x.user)
			'grid':        img.at('grid_name')!
			'meta':        img.get('image_meta').or_(new_dict())
			'tags':        v(tags)
			'date':        v(dt.parse_ts(upload_date.f64() / 1000))
			'video':       img.at('is_video')!
			'width':       img.at('width')!
			'height':      img.at('height')!
			'description': img.get('description').or_(v(''))
		}))
		if data.at('extension')! == v('m3u8') {
			url = 'ytdl:' + url
			data.set('_ytdl_manifest', 'hls')
			data.set('extension', 'mp4')
		}
		x.yield_url(url, data)!
	})!
}

// is_decimal is Python's s.isdecimal().
fn is_decimal(s string) bool {
	return s != '' && s.runes().all(unicodedata.is_decimal(it))
}

fn (mut x Vsco) extract_preload_state(url string) !Value {
	page := x.request(url, notfound: x.subcategory)!.text()
	data := util.json_loads(text.extr(page, '__PRELOADED_STATE__ = ', '<').replace('":undefined',
		'":null'))!
	x.tkn = data.at('users', 'currentUser', 'tkn')!
	return data
}

fn (mut x Vsco) extract_site(data Value) !Value {
	info := data.at('sites', 'siteByUsername', x.user, 'site')!
	x.kwdict.set('site_id', info.at('id')!)
	x.kwdict.set('user_id', info.at('userId')!)
	return info
}

// pagination emits the images of `extra`, a generator, before those of the API.
fn (mut x Vsco) pagination(url string, params Value, key string, extra ?fn (Emit) !, emit Emit) ! {
	headers := {
		'Referer':           '${x.root}/${x.user}'
		'Authorization':     'Bearer ' + x.tkn.to_str()!
		'X-Client-Platform': 'web'
		'X-Client-Build':    '1'
	}

	if images := extra {
		images(fn [emit] (media Value) ! {
			emit(transform_media(media)!)!
		})!
	}

	for {
		data := x.request_json(url, params: params, headers: headers)!
		medias := data.get(key)
		if !medias.truthy() {
			return
		}

		if params.has('cursor') {
			for media in medias.iter()! {
				emit(media.at(media.at('type')!.str())!)!
			}
			cursor := data.get('next_cursor')
			if !cursor.truthy() {
				return
			}
			params.set('cursor', cursor)
		} else {
			for media in medias.iter()! {
				emit(media)!
			}
			params.set('page', params.at('page')!.int() + 1)
		}
	}
}

fn transform_media(media Value) !Value {
	if !media.has('responsiveUrl') {
		return value.none_
	}
	media.set('_id', media.at('id')!)
	media.set('is_video', media.at('isVideo')!)
	media.set('grid_name', media.at('gridName')!)
	media.set('upload_date', media.at('uploadDate')!)
	media.set('responsive_url', media.at('responsiveUrl')!)
	media.set('video_url', media.get('videoUrl'))
	media.set('image_meta', media.get('imageMeta'))
	return media
}

fn transform_video(media Value) ! {
	media.set('is_video', true)
	media.set('grid_name', '')
	media.set('video_url', media.at('playback_url')!)
	media.set('responsive_url', media.at('poster_url')!)
	media.set('upload_date', media.at('created_date')!)
}

// last_media is `data["medias"]["byId"].popitem()[1]["media"]`.
fn last_media(data Value) !Value {
	medias := data.at('medias', 'byId')!.values()
	if medias.len == 0 {
		return value.new_error('KeyError', "'popitem(): dictionary is empty'")
	}
	return medias.last().at('media')!
}

// VscoUser is for a vsco user profile.
struct VscoUser {
	Vsco
}

fn (mut x VscoUser) items() ! {
	base := '${x.root}/${x.user}/'
	x.dispatch_extractors([
		['VscoAvatarExtractor', base + 'avatar'],
		['VscoGalleryExtractor', base + 'gallery'],
		['VscoSpacesExtractor', base + 'spaces'],
		['VscoCollectionExtractor', base + 'collection'],
	], default: ['gallery'])!
}

// VscoGallery is for a vsco user's gallery.
struct VscoGallery {
	Vsco
}

fn (mut x VscoGallery) items() ! {
	x.image_items(mut x)!
}

fn (mut x VscoGallery) images(emit Emit) ! {
	mut sid := value.none_
	if x.user.starts_with('id:') {
		x.extract_preload_state(x.root + '/vsco/gallery')!
		sid = v(x.user[3..])
		x.kwdict.set('site_id', sid)
	} else {
		data := x.extract_preload_state('${x.root}/${x.user}/gallery')!
		sid = x.extract_site(data)!.at('id')!
	}

	url := x.root + '/api/3.0/medias/profile'
	params := value.dict({
		'site_id': sid
		'limit':   v('14')
		'cursor':  value.none_
	})

	x.pagination(url, params, 'media', none, emit)!
}

// VscoCollection is for images from a collection on vsco.co.
struct VscoCollection {
	Vsco
}

fn (mut x VscoCollection) items() ! {
	x.image_items(mut x)!
}

fn (mut x VscoCollection) images(emit Emit) ! {
	data := x.extract_preload_state('${x.root}/${x.user}/collection/1')!
	cid := x.extract_site(data)!.at('siteCollectionId')!.str()
	mids := data.at('collections', 'byId', cid, '1', 'collection')!.iter()!

	url := '${x.root}/api/2.0/collections/${cid}/medias'
	params := value.dict({
		'page': v(2)
		'size': v('20')
	})
	x.pagination(url, params, 'medias', fn [data, mids] (emit Emit) ! {
		for mid in mids {
			emit(data.at('medias', 'byId', mid.at('id')!.str(), 'media')!)!
		}
	}, emit)!
}

// VscoSpace is for a vsco.co space.
struct VscoSpace {
	Vsco
}

fn (mut x VscoSpace) items() ! {
	x.image_items(mut x)!
}

fn (mut x VscoSpace) images(emit Emit) ! {
	data := x.extract_preload_state('${x.root}/spaces/${x.user}')!

	posts := data.at('entities', 'posts')!
	images := data.at('entities', 'postImages')!
	for post in posts.values() {
		post.set('image', images.at(post.at('image')!.str())!)
	}

	space := data.at('spaces', 'byId', x.user)!
	mut list := []Value{}
	for pid in space.at('postsList')!.iter()! {
		list << posts.at(pid.str())!
	}
	space.set('postsList', list)

	x.space_pagination('${x.root}/grpc/spaces/${x.user}/posts', new_dict(), space, emit)!
}

// space_pagination is upstream's _pagination() of this class. `space` is the first page.
fn (mut x VscoSpace) space_pagination(url string, params Value, space Value, emit Emit) ! {
	headers := {
		'Accept':        'application/json'
		'Referer':       '${x.root}/spaces/${x.user}'
		'Content-Type':  'application/json'
		'Authorization': 'Bearer ' + x.tkn.to_str()!
	}

	mut data := space
	for {
		for post in data.at('postsList')!.iter()! {
			media := transform_media(post.at('image')!)!
			seconds := media.at('upload_date', 'sec')!
			media.set('upload_date', if seconds.is_number() {
				v(seconds.int() * 1000)
			} else {
				seconds
			})
			emit(media)!
		}

		cursor := data.at('cursor')!
		if cursor.get('atEnd').truthy() {
			return
		}
		params.set('cursor', cursor.at('postcursorcontext', 'postId')!)

		data = x.request_json(url, params: params, headers: headers)!
	}
}

// VscoSpaces is for a vsco.co user's spaces.
struct VscoSpaces {
	Vsco
}

fn (mut x VscoSpaces) items() ! {
	referer := '${x.root}/${x.user}/spaces'
	state := x.extract_preload_state(referer)!
	uid := x.extract_site(state)!.at('userId')!

	headers := {
		'Accept':        'application/json'
		'Referer':       referer
		'Content-Type':  'application/json'
		'Authorization': 'Bearer ' + x.tkn.to_str()!
	}
	// this would theoretically need to be paginated
	data := x.request_json('${x.root}/grpc/spaces/user/${uid}', headers: headers)!

	for item in data.at('spacesWithRoleList')!.iter()! {
		space := item.at('space')!
		url := '${x.root}/spaces/${space.at('id')!}'
		space.set('_extractor', 'VscoSpaceExtractor')
		x.yield_queue(url, space)!
	}
}

// VscoAvatar is for vsco.co user avatars.
struct VscoAvatar {
	Vsco
}

fn (mut x VscoAvatar) items() ! {
	x.image_items(mut x)!
}

fn (mut x VscoAvatar) images(emit Emit) ! {
	data := x.extract_preload_state('${x.root}/${x.user}/gallery')!
	piid := x.extract_site(data)!.at('profileImageId')!

	// needs GET request, since HEAD does not redirect to full URL
	response := x.request('https://im.vsco.co/' + piid.to_str()!, allow_redirects: false)!

	emit(value.dict({
		'_id':            piid
		'is_video':       v(false)
		'grid_name':      v('')
		'upload_date':    v(0)
		'responsive_url': v(response.headers.get('Location') or {
			return value.new_error('KeyError', "'location'")
		})
		'video_url':      v('')
		'image_meta':     value.none_
		'width':          v(0)
		'height':         v(0)
	}))!
}

// VscoImage is for individual images on vsco.co.
struct VscoImage {
	Vsco
}

fn (mut x VscoImage) items() ! {
	x.image_items(mut x)!
}

fn (mut x VscoImage) images(emit Emit) ! {
	data := x.extract_preload_state('${x.root}/${x.user}/media/${x.group(1)}')!
	emit(transform_media(last_media(data)!)!)!
}

// VscoVideo is for vsco.co video links.
struct VscoVideo {
	Vsco
}

fn (mut x VscoVideo) items() ! {
	x.image_items(mut x)!
}

fn (mut x VscoVideo) images(emit Emit) ! {
	data := x.extract_preload_state('${x.root}/${x.user}/video/${x.group(1)}')!
	media := last_media(data)!

	emit(value.dict({
		'_id':            media.at('id')!
		'is_video':       v(true)
		'grid_name':      v('')
		'upload_date':    media.at('createdDate')!
		'responsive_url': media.at('posterUrl')!
		'video_url':      media.get('playbackUrl')
		'image_meta':     value.none_
		'width':          media.at('width')!
		'height':         media.at('height')!
		'description':    media.at('description')!
	}))!
}
