// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.smugmug.com/
module smugmug

import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.oauth
import gallery_dl.text
import gallery_dl.value { Emit, Value, dict, new_dict, v }

const base_pattern = r'(?:smugmug:(?!album:)(?:https?://)?([^/]+)|(?:https?://)?([\w-]+)\.smugmug\.com)'

// site is what the classes have in common.
const site = Class{
	category:     'smugmug'
	filename_fmt: '{category}_{User[NickName]:?/_/}{Image[UploadKey]}_{Image[ImageKey]}.{extension}'
}

pub const classes = [
	Class{
		...site
		name:          'SmugmugAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{User[NickName]}', '{Album[Name]}']
		archive_fmt:   'a_{Album[AlbumKey]}_{Image[ImageKey]}'
		pattern:       'smugmug:album:([^:]+)\$'
		example:       'smugmug:album:ID'
		new:           fn () Site {
			return &SmugmugAlbum{}
		}
	},
	Class{
		...site
		name:        'SmugmugImageExtractor'
		subcategory: 'image'
		archive_fmt: '{Image[ImageKey]}'
		pattern:     base_pattern + '(?:/[^/?#]+)+/i-([^/?#-]+)'
		example:     'https://USER.smugmug.com/PATH/i-ID'
		new:         fn () Site {
			return &SmugmugImage{}
		}
	},
	Class{
		...site
		name:        'SmugmugPathExtractor'
		subcategory: 'path'
		pattern:     base_pattern + '((?:/[^/?#a-fh-mo-z][^/?#]*)*)/?\$'
		example:     'https://USER.smugmug.com/PATH'
		new:         fn () Site {
			return &SmugmugPath{}
		}
	},
]

// Smugmug is the base of the smugmug extractors.
struct Smugmug {
	extractor.Extractor
mut:
	api    &SmugmugAPI = unsafe { nil }
	videos bool
}

fn empty_user() Value {
	return dict({
		'Uri':           v('')
		'ResponseLevel': v('Public')
		'Name':          v('')
		'NickName':      v('')
		'QuickShare':    v(false)
		'RefTag':        v('')
		'ViewPassHint':  v('')
		'WebUri':        v('')
		'Uris':          value.none_
	})
}

fn (mut x Smugmug) init() ! {
	x.api = new_api(mut x)!
	x.videos = x.config('videos', v(true)).truthy()
	x.session = x.api.session
}

fn (mut x Smugmug) select_format(image Value) !string {
	details := image.at('Uris', 'ImageSizeDetails')!
	mut media := value.none_
	mut fltr := ''

	if x.videos && image.at('IsVideo')!.truthy() {
		fltr = 'VideoSize'
	} else if details.has('ImageSizeOriginal') {
		media = details.at('ImageSizeOriginal')!
	} else {
		fltr = 'ImageSize'
	}

	if !media.truthy() {
		if fltr == '' {
			return value.new_error('NameError', "free variable 'fltr' referenced before assignment in enclosing scope")
		}
		media = largest(details, fltr)!
	}
	delete(image, 'Uris')!

	for key in ['Url', 'Width', 'Height', 'MD5', 'Size', 'Watermarked', 'Bitrate', 'Duration'] {
		if media.has(key) {
			image.set(key, media.at(key)!)
		}
	}
	return image.at('Url')!.str()
}

// largest is the first of the widest sizes whose name starts with `prefix`.
fn largest(details Value, prefix string) !Value {
	mut media := value.none_
	mut width := value.none_
	for name, size in details.items() {
		if !name.starts_with(prefix) {
			continue
		}
		w := size.at('Width')!
		if media.is_none() || w.compare(width)! > 0 {
			media, width = size, w
		}
	}
	if media.is_none() {
		return value.new_error('ValueError', 'max() iterable argument is empty')
	}
	return media
}

// delete is `del d[key]`.
fn delete(d Value, key string) ! {
	d.at(key)!
	d.delete(key)
}

// SmugmugAlbum are smugmug albums.
struct SmugmugAlbum {
	Smugmug
mut:
	album_id string
}

fn (mut x SmugmugAlbum) setup() ! {
	x.album_id = x.group(0)
}

fn (mut x SmugmugAlbum) items() ! {
	album := x.api.album(x.album_id, 'User')!
	user := album.at('Uris')!.get('User').or_(empty_user())

	delete(user, 'Uris')!
	delete(album, 'Uris')!
	data := dict({
		'Album': album
		'User':  user
	})

	x.yield_directory(data)!

	x.api.album_images(x.album_id, 'ImageSizeDetails', fn [mut x, data] (image Value) ! {
		url := x.select_format(image)!
		data.set('Image', image)
		x.yield_url(url, text.nameext_from_url(url, data))!
	})!
}

// SmugmugImage are individual smugmug images.
struct SmugmugImage {
	Smugmug
mut:
	image_id string
}

fn (mut x SmugmugImage) setup() ! {
	x.image_id = x.group(2)
}

fn (mut x SmugmugImage) items() ! {
	image := x.api.image(x.image_id, 'ImageSizeDetails')!
	url := x.select_format(image)!

	data := dict({
		'Image': image
	})
	text.nameext_from_url(url, data)

	x.yield_directory(data)!
	x.yield_url(url, data)!
}

// SmugmugPath are smugmug albums from URL paths and users.
struct SmugmugPath {
	Smugmug
mut:
	domain string
	user   string
	path   string
}

fn (mut x SmugmugPath) setup() ! {
	x.domain, x.user, x.path = x.group(0), x.group(1), x.group(2)
}

fn (mut x SmugmugPath) items() ! {
	if x.user == '' {
		x.user = x.api.site_user(x.domain)!.at('NickName')!.to_str()!
	}

	if x.path != '' {
		node := if x.path.starts_with('/gallery/n-') {
			x.api.node(x.path[11..], '')!
		} else {
			data := x.api.user_urlpathlookup(x.user, x.path)!
			data.at('Uris', 'Node')!
		}

		type_ := node.at('Type')!
		if type_ == v('Album') {
			x.send_node(node)!
		} else if type_ == v('Folder') {
			x.album_nodes(node, fn [mut x] (child Value) ! {
				x.send_node(child)!
			})!
		}
	} else {
		x.api.user_albums(x.user, '', fn [mut x] (album Value) ! {
			uri := 'smugmug:album:' + album.at('AlbumKey')!.to_str()!
			album.set('_extractor', 'SmugmugAlbumExtractor')
			x.yield_queue(uri, album)!
		})!
	}
}

fn (mut x SmugmugPath) send_node(node Value) ! {
	_, _, album_id := text.rpartition(node.at('Uris', 'Album')!.as_str('rpartition')!, '/')
	node.set('_extractor', 'SmugmugAlbumExtractor')
	x.yield_queue('smugmug:album:' + album_id, node)!
}

// album_nodes emits all descendant album nodes of 'root'
fn (mut x SmugmugPath) album_nodes(root Value, emit Emit) ! {
	x.api.node_children(root.at('NodeID')!.to_str()!, '', fn [mut x, emit] (node Value) ! {
		type_ := node.at('Type')!
		if type_ == v('Album') {
			emit(node)!
		} else if type_ == v('Folder') {
			x.album_nodes(node, emit)!
		}
	})!
}

const api_domain = 'api.smugmug.com'
const api_key = 'RCVHDGjcbc4Fhzq4qzqLdZmvwmwB6LM2'
const api_secret = 'jGrdndvJqhTx8XSNs7TFTSSthhZHq92ddMpbpDpkDVNM7TDgnvLFMtfB5Mg5kH73'

// SmugmugAPI is a minimal interface for the smugmug API v2.
@[heap]
struct SmugmugAPI {
	oauth.OAuth1API
	subcategory string // of the extractor's class
}

fn new_api(mut x Smugmug) !&SmugmugAPI {
	mut base := x.base()
	return &SmugmugAPI{
		OAuth1API:   oauth.new_api(mut base, v(api_key), v(api_secret))!
		subcategory: x.cls.subcategory
	}
}

fn (mut a SmugmugAPI) album(album_id string, expands string) !Value {
	return a.expansion('album/' + album_id, expands, new_dict())!
}

fn (mut a SmugmugAPI) image(image_id string, expands string) !Value {
	return a.expansion('image/' + image_id, expands, new_dict())!
}

fn (mut a SmugmugAPI) node(node_id string, expands string) !Value {
	return a.expansion('node/' + node_id, expands, new_dict())!
}

fn (mut a SmugmugAPI) user(username string, expands string) !Value {
	return a.expansion('user/' + username, expands, new_dict())!
}

fn (mut a SmugmugAPI) album_images(album_id string, expands string, emit Emit) ! {
	a.pagination('album/' + album_id + '!images', expands, emit)!
}

fn (mut a SmugmugAPI) node_children(node_id string, expands string, emit Emit) ! {
	a.pagination('node/' + node_id + '!children', expands, emit)!
}

fn (mut a SmugmugAPI) user_albums(username string, expands string, emit Emit) ! {
	a.pagination('user/' + username + '!albums', expands, emit)!
}

fn (mut a SmugmugAPI) site_user(domain string) !Value {
	return a.call('!siteuser', new_dict(), domain)!.at('Response', 'User')!
}

fn (mut a SmugmugAPI) user_urlpathlookup(username string, path string) !Value {
	endpoint := 'user/' + username + '!urlpathlookup'
	params := dict({
		'urlpath': v(path)
	})
	return a.expansion(endpoint, 'Node', params)!
}

fn (mut a SmugmugAPI) call(endpoint string, params Value, domain string) !Value {
	url := 'https://${domain}/api/v2/${endpoint}'
	if a.api_key.truthy() {
		params.set('APIKey', a.api_key)
	}
	params.set('_verbosity', '1')

	response := a.request(url,
		params:  params
		headers: {
			'Accept': 'application/json'
		}
	)!
	data := response.json() or { return exception.not_found(a.subcategory) }

	code := data.at('Code')!.to_int()!.int()
	if 200 <= code && code < 400 {
		return data
	}
	if code == 404 {
		return exception.not_found(a.subcategory)
	}
	if code == 429 {
		return exception.abort('Rate limit reached')
	}
	a.log.debug(data.str())
	return exception.abort('API request failed')
}

fn (mut a SmugmugAPI) expansion(endpoint string, expands string, params Value) !Value {
	result := apply_expansions(a.call(extend(endpoint, expands), params, api_domain)!, expands)!
	if result.len == 0 {
		return exception.not_found('')
	}
	return result[0]
}

fn (mut a SmugmugAPI) pagination(endpoint_ string, expands string, emit Emit) ! {
	endpoint := extend(endpoint_, expands)
	count := 100
	mut start := 1
	params := dict({
		'start': v(start)
		'count': v(count)
	})

	for {
		data := a.call(endpoint, params, api_domain)!
		for obj in apply_expansions(data, expands)! {
			emit(obj)!
		}

		if !data.at('Response', 'Pages')!.has('NextPage') {
			return
		}
		start += count
		params.set('start', start)
	}
}

fn extend(endpoint string, expands string) string {
	return if expands != '' { endpoint + '?_expand=' + expands } else { endpoint }
}

// apply_expansions are the objects of a response, with those that they refer to in their 'Uris'.
fn apply_expansions(data Value, expands string) ![]Value {
	response := unwrap(data.at('Response')!)!
	objs := if response.is_list() { response.arr() } else { [response] }

	if data.has('Expansions') {
		if expands == '' {
			return value.new_error('AttributeError', "'NoneType' object has no attribute 'split'")
		}
		expansions := data.at('Expansions')!

		for obj in objs {
			uris := obj.at('Uris')!

			for name in expands.split(',') {
				if uris.has(name) {
					uri := uris.at(name)!
					uris.set(name, unwrap(expansions.at(uri.str())!)!)
				}
			}
		}
	}

	return objs
}

fn unwrap(response Value) !Value {
	locator := response.at('Locator')!.str()
	return if response.has(locator) { response.at(locator)! } else { value.new_list() }
}
