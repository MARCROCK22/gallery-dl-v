// Copyright 2017-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.flickr.com/
module flickr

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.oauth
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.|secure\.|m\.)?flickr\.com'

// site is what the classes have in common.
const site = Class{
	category:             'flickr'
	filename_fmt:         '{category}_{id}.{extension}'
	root:                 'https://www.flickr.com'
	request_interval:     '1.0-2.0'
	request_interval_min: 0.5
}

pub const classes = [
	Class{
		...site
		name:          'FlickrImageExtractor'
		subcategory:   'image'
		directory_fmt: ['{category}', '{user[username]}']
		archive_fmt:   '{id}'
		pattern:       r'(?:https?://)?(?:(?:(?:www\.|secure\.|m\.)?flickr\.com/photos/[^/?#]+/|[\w-]+\.static\.?flickr\.com/(?:\d+/)+)(\d+)|flic\.kr/p/([A-Za-z1-9]+))'
		example:       'https://www.flickr.com/photos/USER/12345'
		new:           fn () Site {
			return &FlickrImage{}
		}
	},
	Class{
		...site
		name:          'FlickrAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{user[username]}', 'Albums', '{album[id]} {album[title]}']
		archive_fmt:   'a_{album[id]}_{id}'
		pattern:       base_pattern + r'/photos/([^/?#]+)/(?:album|set)s(?:/(\d+))?'
		example:       'https://www.flickr.com/photos/USER/albums/12345'
		new:           fn () Site {
			return &FlickrAlbum{}
		}
	},
	Class{
		...site
		name:          'FlickrGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{user[username]}', 'Galleries',
			'{gallery[gallery_id]} {gallery[title]}']
		archive_fmt:   'g_{gallery[id]}_{id}'
		pattern:       base_pattern + r'/photos/([^/?#]+)/galleries/(\d+)'
		example:       'https://www.flickr.com/photos/USER/galleries/12345/'
		new:           fn () Site {
			return &FlickrGallery{}
		}
	},
	Class{
		...site
		name:          'FlickrGroupExtractor'
		subcategory:   'group'
		directory_fmt: ['{category}', 'Groups', '{group[groupname]}']
		archive_fmt:   'G_{group[nsid]}_{id}'
		pattern:       base_pattern + '/groups/([^/?#]+)'
		example:       'https://www.flickr.com/groups/NAME/'
		new:           fn () Site {
			return &FlickrGroup{}
		}
	},
	Class{
		...site
		name:          'FlickrUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user[username]}']
		archive_fmt:   'u_{user[nsid]}_{id}'
		pattern:       base_pattern + '/photos/([^/?#]+)/?\$'
		example:       'https://www.flickr.com/photos/USER/'
		new:           fn () Site {
			return &FlickrUser{}
		}
	},
	Class{
		...site
		name:          'FlickrFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{user[username]}', 'Favorites']
		archive_fmt:   'f_{user[nsid]}_{id}'
		pattern:       base_pattern + '/photos/([^/?#]+)/favorites'
		example:       'https://www.flickr.com/photos/USER/favorites'
		new:           fn () Site {
			return &FlickrFavorite{}
		}
	},
	Class{
		...site
		name:          'FlickrSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search[text]}']
		archive_fmt:   's_{search}_{id}'
		pattern:       base_pattern + r'/search/?\?([^#]+)'
		example:       'https://flickr.com/search/?text=QUERY'
		new:           fn () Site {
			return &FlickrSearch{}
		}
	},
]

// Flickr is the base of the flickr extractors.
struct Flickr {
	extractor.Extractor
mut:
	api     &FlickrAPI = unsafe { nil }
	user    Value
	item_id string
	// download is whether to use the download URLs of photos.
	download bool
}

// PhotoSite is a site whose items() is photo_items().
interface PhotoSite {
	Site
mut:
	flickr() &Flickr
	// metadata returns general metadata.
	metadata() !Value
	// photos emits all relevant photo objects.
	photos(emit Emit) !
}

fn (mut x Flickr) flickr() &Flickr {
	return unsafe { &x }
}

fn (mut x Flickr) init() ! {
	x.item_id = x.group(0)
	x.download = x.config('urls') == v('download')
}

// photo_items is FlickrExtractor.items().
fn photo_items(mut s PhotoSite) ! {
	mut x := s.flickr()
	x.api = new_api(mut x)!

	data := s.metadata()!
	s.photos(fn [mut x, data] (item Value) ! {
		photo := x.api.extract_format(item) or {
			failure := err
			x.log.warning('Skipping photo ${item.at('id')!} (${exception.name(failure)}: ${failure.msg()})')
			x.log.traceback(failure)
			return
		}
		photo.update(data)
		url := x.file_url(photo)!
		x.yield_directory(photo)!
		x.yield_url(url, text.nameext_from_url(url, photo))!
	})!
}

fn (mut x Flickr) metadata() !Value {
	x.user = x.api.urls_lookup_user(x.item_id)!
	if x.config('profile', v(false)).truthy() {
		x.user.update(x.api.people_get_info(x.user.at('nsid')!)!)
	}
	return dict({
		'user': x.user
	})
}

fn (x &Flickr) file_url(photo Value) !string {
	url := photo.at('url')!
	if !x.download {
		return url.str()
	}
	if !url.is_str() {
		return value.new_error('TypeError', "argument of type '${url.type_name()}' is not iterable")
	}

	if url.s.contains('/video/') {
		return url.s
	}

	path, _, ext := text.rpartition(url.s, '.')
	return path + '_d.' + ext
}

struct FlickrImage {
	Flickr
}

fn (mut x FlickrImage) items() ! {
	x.api = new_api(mut x.Flickr)!

	mut item_id := v(x.group(0))
	if x.has_group(1) {
		alphabet := '123456789abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ'
		item_id = v(i64(util.bdecode(x.group(1), alphabet)))
	}

	photo := x.api.photos_get_info(item_id)!

	x.api.extract_metadata(photo, false)!
	if photo.at('media')! == v('video') && x.api.videos {
		x.api.extract_video(photo)!
	} else {
		x.api.extract_photo(photo)!
	}

	if x.config('profile', v(false)).truthy() {
		photo.set('user', x.api.people_get_info(photo.at('owner', 'nsid')!)!)
	} else {
		photo.set('user', photo.at('owner')!)
	}

	photo.set('title', photo.at('title', '_content')!)
	photo.set('comments', text.parse_int(photo.at('comments', '_content')!))
	photo.set('description', photo.at('description', '_content')!)
	photo.set('tags', raw_tags(photo)!)
	photo.set('date', dt.parse_ts(photo.at('dateuploaded')!))
	photo.set('views', text.parse_int(photo.at('views')!))
	photo.set('id', text.parse_int(photo.at('id')!))

	if photo.has('location') {
		location := photo.at('location')!
		for key in location.keys() {
			val := location.at(key)!
			if val.is_dict() {
				location.set(key, val.at('_content')!)
			}
		}
	}

	url := x.file_url(photo)!
	x.yield_directory(photo)!
	x.yield_url(url, text.nameext_from_url(url, photo))!
}

fn raw_tags(photo Value) !Value {
	tags := new_list()
	for tag in photo.at('tags', 'tag')!.iter()! {
		tags.push(tag.at('raw')!)
	}
	return tags
}

struct FlickrAlbum {
	Flickr
mut:
	album_id string
}

fn (mut x FlickrAlbum) items() ! {
	x.album_id = x.group(1)
	if x.album_id != '' {
		photo_items(mut x)!
	} else {
		x.album_items()!
	}
}

fn (mut x FlickrAlbum) album_items() ! {
	x.api = new_api(mut x.Flickr)!

	data := x.Flickr.metadata()!
	data.set('_extractor', 'FlickrAlbumExtractor')

	x.api.photosets_get_list(x.user.at('nsid')!, fn [mut x, data] (album Value) ! {
		clean_info(album)!.update(data)
		url := 'https://www.flickr.com/photos/${x.user.at('path_alias')!}/albums/${album.at('id')!}'
		x.yield_queue(url, album)!
	})!
}

fn (mut x FlickrAlbum) metadata() !Value {
	data := x.Flickr.metadata()!
	nsid := x.user.at('nsid')!
	data.set('album', x.api.photosets_get_info(x.album_id, nsid) or {
		x.log.warning('${x.album_id}: Unable to retrieve album metadata')
		new_dict()
	})
	return data
}

fn (mut x FlickrAlbum) photos(emit Emit) ! {
	x.api.photosets_get_photos(x.album_id, emit)!
}

struct FlickrGallery {
	Flickr
mut:
	gallery_id string
}

fn (mut x FlickrGallery) items() ! {
	photo_items(mut x)!
}

fn (mut x FlickrGallery) metadata() !Value {
	data := x.Flickr.metadata()!
	x.gallery_id = x.group(1)
	data.set('gallery', x.api.galleries_get_info(x.gallery_id)!)
	return data
}

fn (mut x FlickrGallery) photos(emit Emit) ! {
	x.api.galleries_get_photos(x.gallery_id, emit)!
}

struct FlickrGroup {
	Flickr
mut:
	group_ Value
}

fn (mut x FlickrGroup) items() ! {
	photo_items(mut x)!
}

fn (mut x FlickrGroup) metadata() !Value {
	x.group_ = x.api.urls_lookup_group(x.item_id)!
	return dict({
		'group': x.group_
	})
}

fn (mut x FlickrGroup) photos(emit Emit) ! {
	x.api.groups_pools_get_photos(x.group_.at('nsid')!, emit)!
}

struct FlickrUser {
	Flickr
}

fn (mut x FlickrUser) items() ! {
	photo_items(mut x)!
}

fn (mut x FlickrUser) photos(emit Emit) ! {
	x.api.people_get_photos(x.user.at('nsid')!, emit)!
}

struct FlickrFavorite {
	Flickr
}

fn (mut x FlickrFavorite) items() ! {
	photo_items(mut x)!
}

fn (mut x FlickrFavorite) photos(emit Emit) ! {
	x.api.favorites_get_list(x.user.at('nsid')!, emit)!
}

struct FlickrSearch {
	Flickr
mut:
	search Value
}

fn (mut x FlickrSearch) items() ! {
	photo_items(mut x)!
}

fn (mut x FlickrSearch) metadata() !Value {
	x.search = text.parse_query(x.group(0))
	if !x.search.has('text') {
		x.search.set('text', '')
	}
	return dict({
		'search': x.search
	})
}

fn (mut x FlickrSearch) photos(emit Emit) ! {
	x.api.photos_search(x.search, emit)!
}

const api_url = 'https://api.flickr.com/services/rest/'
const api_secret = ''

struct Format {
	id    string
	name  string
	width int // 0 is upstream's None
}

const formats = [
	Format{'o', 'Original', 0},
	Format{'6k', 'X-Large 6K', 6144},
	Format{'5k', 'X-Large 5K', 5120},
	Format{'4k', 'X-Large 4K', 4096},
	Format{'3k', 'X-Large 3K', 3072},
	Format{'k', 'Large 2048', 2048},
	Format{'h', 'Large 1600', 1600},
	Format{'l', 'Large', 1024},
	Format{'c', 'Medium 800', 800},
	Format{'z', 'Medium 640', 640},
	Format{'m', 'Medium', 500},
	Format{'n', 'Small 320', 320},
	Format{'s', 'Small', 240},
	Format{'q', 'Large Square', 150},
	Format{'t', 'Thumbnail', 100},
	Format{'s', 'Square', 75},
]

const video_formats = {
	'orig':        9
	'1080p':       8
	'720p':        7
	'360p':        6
	'288p':        5
	'700':         4
	'300':         3
	'100':         2
	'appletv':     1
	'iphone_wifi': 0
}

const licenses = {
	'0':  'All Rights Reserved'
	'1':  'Attribution-NonCommercial-ShareAlike License'
	'2':  'Attribution-NonCommercial License'
	'3':  'Attribution-NonCommercial-NoDerivs License'
	'4':  'Attribution License'
	'5':  'Attribution-ShareAlike License'
	'6':  'Attribution-NoDerivs License'
	'7':  'No known copyright restrictions'
	'8':  'United States Government Work'
	'9':  'Public Domain Dedication (CC0)'
	'10': 'Public Domain Mark'
}

// FlickrAPI is a minimal interface for the flickr API.
//
// https://www.flickr.com/services/api/
@[heap]
struct FlickrAPI {
	oauth.OAuth1API
	videos        bool
	meta_exif     bool
	meta_info     bool
	meta_contexts bool
mut:
	extractor &Flickr
	maxsize   f64 // 0 for no limit
	formats   []Format
}

fn new_api(mut x Flickr) !&FlickrAPI {
	mut base := x.base()
	mut a := &FlickrAPI{
		OAuth1API:     oauth.new_api(mut base, api_key(mut x)!, v(api_secret))!
		extractor:     x.flickr()
		videos:        x.config('videos', v(true)).truthy()
		meta_exif:     x.config('exif', v(false)).truthy()
		meta_info:     x.config('info', v(false)).truthy()
		meta_contexts: x.config('contexts', v(false)).truthy()
	}

	maxsize := x.config('size-max')
	if maxsize.is_str() {
		if format := formats.filter(maxsize.s in [it.id, it.name])[0] {
			a.maxsize = format.width
		} else {
			// upstream forgets the value before it logs it
			x.log.warning("Could not match 'None' to any format")
		}
	} else if maxsize.truthy() {
		a.maxsize = maxsize.to_f64()!
	}
	for format in formats {
		if a.maxsize == 0 || format.width == 0 || format.width <= a.maxsize {
			a.formats << format
		}
	}
	a.formats = a.formats#[..8]
	return a
}

// api_key is FlickrAPI.API_KEY.
fn api_key(mut x Flickr) !Value {
	cached := x.cache('flickr._extract_apikey', fn [mut x] () !Value {
		x.log.info('Retrieving public API key')
		response := x.request(x.root + '/photos/')!
		key := text.extr(response.text(), '.flickr.api.site_key = "', '"')
		return v([v(key), extractor.cookie_jar(response.cookies)])
	}, exp: 3600)!
	x.cookies_update(cached.idx(1)!)
	return cached.idx(0)!
}

// favorites_get_list emits the user's favorite photos.
fn (mut a FlickrAPI) favorites_get_list(user_id Value, emit Emit) ! {
	a.pagination('favorites.getList', dict({
		'user_id': user_id
	}), emit)!
}

// galleries_get_info gets information about a gallery.
fn (mut a FlickrAPI) galleries_get_info(gallery_id string) !Value {
	gallery := a.call('galleries.getInfo', dict({
		'gallery_id': v(gallery_id)
	}))!.at('gallery')!
	return clean_info(gallery)!
}

// galleries_get_photos emits the photos of a gallery.
fn (mut a FlickrAPI) galleries_get_photos(gallery_id string, emit Emit) ! {
	a.pagination('galleries.getPhotos', dict({
		'gallery_id': v(gallery_id)
	}), emit)!
}

// groups_pools_get_photos emits the pool photos of a given group.
fn (mut a FlickrAPI) groups_pools_get_photos(group_id Value, emit Emit) ! {
	a.pagination('groups.pools.getPhotos', dict({
		'group_id': group_id
	}), emit)!
}

// people_get_info gets information about a user.
fn (mut a FlickrAPI) people_get_info(user_id Value) !Value {
	data := a.call('people.getInfo', dict({
		'user_id': user_id
	}))!

	user := data.at('person') or { return data }
	clean_person(user) or {}
	return user
}

fn clean_person(user Value) ! {
	for key in ['description', 'username', 'realname', 'location', 'profileurl', 'photosurl',
		'mobileurl'] {
		if user.get(key).is_dict() {
			user.set(key, user.at(key, '_content')!)
		}
	}
	photos := user.at('photos')!
	for key in ['count', 'firstdate', 'firstdatetaken'] {
		if photos.get(key).is_dict() {
			photos.set(key, photos.at(key, '_content')!)
		}
	}
}

// people_get_photos emits the photos from the given user's photostream.
fn (mut a FlickrAPI) people_get_photos(user_id Value, emit Emit) ! {
	a.pagination('people.getPhotos', dict({
		'user_id': user_id
	}), emit)!
}

// photos_get_all_contexts returns all visible sets and pools the photo belongs to.
fn (mut a FlickrAPI) photos_get_all_contexts(photo_id Value) !Value {
	data := a.call('photos.getAllContexts', dict({
		'photo_id': photo_id
	}))!
	delete(data, 'stat')!
	return data
}

// photos_get_exif retrieves a list of EXIF/TIFF/GPS tags for a given photo.
fn (mut a FlickrAPI) photos_get_exif(photo_id Value) !Value {
	return a.call('photos.getExif', dict({
		'photo_id': photo_id
	}))!.at('photo')!
}

// photos_get_info gets information about a photo.
fn (mut a FlickrAPI) photos_get_info(photo_id Value) !Value {
	return a.call('photos.getInfo', dict({
		'photo_id': photo_id
	}))!.at('photo')!
}

// photos_get_sizes returns the available sizes for a photo.
fn (mut a FlickrAPI) photos_get_sizes(photo_id Value) ![]Value {
	sizes := a.call('photos.getSizes', dict({
		'photo_id': photo_id
	}))!.at('sizes', 'size')!.iter()!
	if a.maxsize != 0 {
		for index, size in sizes {
			if index > 0 && (size.at('width')!.to_int()!.f64() > a.maxsize
				|| size.at('height')!.to_int()!.f64() > a.maxsize) {
				return sizes[..index]
			}
		}
	}
	return sizes
}

// photos_search emits the photos matching some criteria.
fn (mut a FlickrAPI) photos_search(params Value, emit Emit) ! {
	a.pagination('photos.search', params.copy(), emit)!
}

// photosets_get_info gets information about a photoset.
fn (mut a FlickrAPI) photosets_get_info(photoset_id string, user_id Value) !Value {
	photoset := a.call('photosets.getInfo', dict({
		'photoset_id': v(photoset_id)
		'user_id':     user_id
	}))!.at('photoset')!
	return clean_info(photoset)!
}

// photosets_get_list emits the photosets belonging to the specified user.
fn (mut a FlickrAPI) photosets_get_list(user_id Value, emit Emit) ! {
	a.pages('photosets.getList', dict({
		'user_id': user_id
	}), 'photosets', 'photoset', emit)!
}

// photosets_get_photos emits the photos in a set.
fn (mut a FlickrAPI) photosets_get_photos(photoset_id string, emit Emit) ! {
	a.pagination('photosets.getPhotos', dict({
		'photoset_id': v(photoset_id)
	}), emit, 'photoset')!
}

// urls_lookup_group returns a group NSID, given the url to a group's page.
fn (mut a FlickrAPI) urls_lookup_group(groupname string) !Value {
	group := a.call('urls.lookupGroup', dict({
		'url': v('https://www.flickr.com/groups/' + groupname)
	}))!.at('group')!
	return dict({
		'nsid':       group.at('id')!
		'path_alias': v(groupname)
		'groupname':  group.at('groupname', '_content')!
	})
}

// urls_lookup_user returns a user NSID, given the url to a user's photos or profile.
fn (mut a FlickrAPI) urls_lookup_user(username string) !Value {
	user := a.call('urls.lookupUser', dict({
		'url': v('https://www.flickr.com/photos/' + username)
	}))!.at('user')!
	return dict({
		'nsid':       user.at('id')!
		'username':   user.at('username', '_content')!
		'path_alias': v(username)
	})
}

// video_get_stream_info returns the best of all available video streams.
fn (mut a FlickrAPI) video_get_stream_info(video_id Value, secret Value) !Value {
	params := dict({
		'photo_id': video_id
	})
	if secret.truthy() {
		params.set('secret', secret)
	} else {
		params.set('secret', a.call('photos.getInfo', params)!.at('photo', 'secret')!)
	}
	streams := a.call('video.getStreamInfo', params)!.at('streams', 'stream')!.iter()!
	mut best := streams[0] or {
		return value.new_error('ValueError', 'max() arg is an empty sequence')
	}
	mut best_format := -1
	for stream in streams {
		type_ := stream.at('type')!
		format := if type_.is_str() { video_formats[type_.s] or { 0 } } else { 0 }
		if format > best_format {
			best, best_format = stream, format
		}
	}
	return best
}

fn (mut a FlickrAPI) call(method string, params Value) !Value {
	params.set('method', 'flickr.' + method)
	params.set('format', 'json')
	params.set('nojsoncallback', '1')
	if a.api_key.truthy() {
		params.set('api_key', a.api_key)
	}
	response := a.request(api_url, params: params)!
	data := response.json() or {
		dict({
			'code':    v(-1)
			'message': value.bytes(response.content()!)
		})
	}
	if data.has('code') {
		msg := data.get_or('message', '')
		text_ := if msg.truthy() { msg.str() } else { '' }
		a.log.debug('Server response: ${data}')
		code := data.at('code')!
		if code == v(1) {
			return exception.not_found(a.extractor.subcategory)
		} else if code == v(2) {
			return exception.authorization(text_)
		} else if code == v(98) {
			return exception.authentication(text_)
		} else if code == v(99) {
			return exception.authorization(text_)
		}
		// a TypeError for the bytes of a response that is not JSON
		return exception.abort('API request failed: ' + msg.to_str()!)
	}
	return data
}

fn (mut a FlickrAPI) pagination(method string, params Value, emit Emit, key ...string) ! {
	mut extras := 'description,date_upload,tags,views,media,path_alias,owner_name,'
	includes := a.extractor.config('metadata')
	if includes.truthy() {
		extras += if includes.is_list() {
			includes.join(',')
		} else if includes.is_str() {
			includes.s
		} else {
			'license,date_taken,original_format,last_update,geo,machine_tags,o_dims'
		} + ','
	}
	extras += a.formats.map('url_' + it.id).join(',')

	params.set('extras', extras)
	a.pages(method, params, key[0] or { 'photos' }, 'photo', emit)!
}

// pages is the loop over all pages of _pagination() and _pagination_sets().
fn (mut a FlickrAPI) pages(method string, params Value, key string, items string, emit Emit) ! {
	for page := 1; true; page++ {
		params.set('page', page)
		data := a.call(method, params)!.at(key)!
		for item in data.at(items)!.iter()! {
			emit(item)!
		}
		if v(page).compare(data.at('pages')!)! >= 0 {
			return
		}
	}
}

fn (mut a FlickrAPI) extract_format(photo Value) !Value {
	photo.set('description', text.strip(photo.at('description', '_content')!.as_str('strip')!))
	photo.set('views', text.parse_int(photo.at('views')!))
	photo.set('date', dt.parse_ts(photo.at('dateupload')!))
	photo.set('tags', text.split_ws(photo.at('tags')!.as_str('split')!))

	a.extract_metadata(photo, true)!
	photo.set('id', text.parse_int(photo.at('id')!))

	if !photo.has('owner') {
		photo.set('owner', a.extractor.user)
	} else if !a.meta_info {
		photo.set('owner', dict({
			'nsid':       photo.at('owner')!
			'username':   photo.at('ownername')!
			'path_alias': photo.at('pathalias')!
		}))
	}

	delete(photo, 'pathalias')!
	delete(photo, 'ownername')!

	if photo.at('media')! == v('video') && a.videos {
		return a.extract_video(photo)!
	}

	for format in a.formats {
		key := 'url_' + format.id
		if photo.has(key) {
			width := text.parse_int(photo.at('width_' + format.id)!)
			height := text.parse_int(photo.at('height_' + format.id)!)
			photo.set('width', width)
			photo.set('height', height)
			if a.maxsize != 0 && (width > a.maxsize || height > a.maxsize) {
				continue
			}
			photo.set('url', photo.at(key)!)
			photo.set('label', format.name)

			// remove excess data
			for name in photo.keys() {
				if name.starts_with('url_') || name.starts_with('width_')
					|| name.starts_with('height_') {
					photo.delete(name)
				}
			}
			return photo
		}
	}
	return a.extract_photo(photo)!
}

fn (mut a FlickrAPI) extract_photo(photo Value) !Value {
	sizes := a.photos_get_sizes(photo.at('id')!)!
	size := v(sizes).idx(-1)!
	photo.set('url', size.at('source')!)
	photo.set('label', size.at('label')!)
	photo.set('width', text.parse_int(size.at('width')!))
	photo.set('height', text.parse_int(size.at('height')!))
	return photo
}

fn (mut a FlickrAPI) extract_video(photo Value) !Value {
	stream := a.video_get_stream_info(photo.at('id')!, photo.get('secret'))!
	photo.set('url', stream.at('_content')!)
	photo.set('label', stream.at('type')!)
	photo.set('width', 0)
	photo.set('height', 0)
	return photo
}

fn (mut a FlickrAPI) extract_metadata(photo Value, info bool) ! {
	if info && a.meta_info {
		a.extract_info(photo) or { a.unavailable('info', photo, err)! }
	}

	if a.meta_exif {
		if exif := a.photos_get_exif(photo.at('id')!) {
			photo.update(exif)
		} else {
			a.unavailable('exif', photo, err)!
		}
	}

	if a.meta_contexts {
		if contexts := a.photos_get_all_contexts(photo.at('id')!) {
			photo.update(contexts)
		} else {
			a.unavailable('contexts', photo, err)!
		}
	}

	if photo.has('license') {
		license := photo.at('license')!
		name := if license.is_str() { licenses[license.s] or { '' } } else { '' }
		photo.set('license_name', if name != '' { v(name) } else { value.none_ })
	}
}

fn (mut a FlickrAPI) extract_info(photo Value) ! {
	photo.update(a.photos_get_info(photo.at('id')!)!)
	photo.set('title', photo.at('title', '_content')!)
	photo.set('comments', text.parse_int(photo.at('comments', '_content')!))
	photo.set('description', photo.at('description', '_content')!)
	photo.set('tags', raw_tags(photo)!)
	photo.set('views', text.parse_int(photo.at('views')!))
	photo.set('id', text.parse_int(photo.at('id')!))
}

fn (mut a FlickrAPI) unavailable(data string, photo Value, err IError) ! {
	a.log.warning("Unable to retrieve '${data}' data for ${photo.at('id')!} (${exception.name(err)}: ${err.msg()})")
}

fn clean_info(info Value) !Value {
	info.set('title', info.at('title', '_content')!)
	info.set('description', info.at('description', '_content')!)
	return info
}

// delete is Python's `del d[key]`.
fn delete(d Value, key string) ! {
	d.at(key)!
	d.delete(key)
}
