// Copyright 2015-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imgur.com/
module imgur

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.|[im]\.)?imgur\.(?:com|io)'

// site is what the classes have in common.
const site = Class{
	category: 'imgur'
	root:     'https://imgur.com'
}

pub const classes = [
	Class{
		...site
		name:         'ImgurImageExtractor'
		subcategory:  'image'
		filename_fmt: '{category}_{id}{title:?_//}.{extension}'
		archive_fmt:  '{id}'
		pattern:      base_pattern + r'/(?!gallery|search)(?:r/\w+/)?(?:[^/?#]+-)?(\w{7}|\w{5})[sbtmlh]?'
		example:      'https://imgur.com/abcdefg'
		new:          fn () Site {
			return &ImgurImage{}
		}
	},
	Class{
		...site
		name:          'ImgurAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album[id]}{album[title]:? - //}']
		filename_fmt:  '{category}_{album[id]}_{num:>03}_{id}.{extension}'
		archive_fmt:   '{album[id]}_{id}'
		pattern:       base_pattern + r'/a/(?:[^/?#]+-)?(\w{7}|\w{5})'
		example:       'https://imgur.com/a/abcde'
		new:           fn () Site {
			return &ImgurAlbum{}
		}
	},
	Class{
		...site
		name:        'ImgurGalleryExtractor'
		subcategory: 'gallery'
		pattern:     base_pattern + r'/(?:gallery|t/\w+)/(?:[^/?#]+-)?(\w{7}|\w{5})'
		example:     'https://imgur.com/gallery/abcde'
		new:         fn () Site {
			return &ImgurGallery{}
		}
	},
	Class{
		...site
		name:        'ImgurUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/user/(?!me(?:/|$|\?|#))([^/?#]+)(?:/posts|/submitted)?/?$'
		example:     'https://imgur.com/user/USER'
		new:         fn () Site {
			return &ImgurUser{}
		}
	},
	Class{
		...site
		name:        'ImgurFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     base_pattern + '/user/([^/?#]+)/favorites/?\$'
		example:     'https://imgur.com/user/USER/favorites'
		new:         fn () Site {
			return &ImgurFavorite{}
		}
	},
	Class{
		...site
		name:        'ImgurFavoriteFolderExtractor'
		subcategory: 'favorite-folder'
		pattern:     base_pattern + r'/user/([^/?#]+)/favorites/folder/(\d+)'
		example:     'https://imgur.com/user/USER/favorites/folder/12345/TITLE'
		new:         fn () Site {
			return &ImgurFavoriteFolder{}
		}
	},
	Class{
		...site
		name:        'ImgurMeExtractor'
		subcategory: 'me'
		pattern:     base_pattern + '/user/me(?:/posts)?(/hidden)?'
		example:     'https://imgur.com/user/me'
		new:         fn () Site {
			return &ImgurMe{}
		}
	},
	Class{
		...site
		name:        'ImgurSubredditExtractor'
		subcategory: 'subreddit'
		pattern:     base_pattern + '/r/([^/?#]+)/?\$'
		example:     'https://imgur.com/r/SUBREDDIT'
		new:         fn () Site {
			return &ImgurSubreddit{}
		}
	},
	Class{
		...site
		name:        'ImgurTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '/t/([^/?#]+)\$'
		example:     'https://imgur.com/t/TAG'
		new:         fn () Site {
			return &ImgurTag{}
		}
	},
	Class{
		...site
		name:        'ImgurSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search(?:/[^?#]+)?/?\?q=([^&#]+)'
		example:     'https://imgur.com/search?q=UERY'
		new:         fn () Site {
			return &ImgurSearch{}
		}
	},
]

struct Imgur {
	extractor.Extractor
mut:
	key string
	api ImgurApi
	mp4 bool
}

fn (mut x Imgur) setup() ! {
	x.key = x.group(0)
}

fn (mut x Imgur) init() ! {
	x.api = new_api(mut x.Extractor)
	x.mp4 = x.config('mp4', v(true)).truthy()
}

fn (mut x Imgur) prepare(image Value) !string {
	image.update(image.at('metadata')!)
	image.delete('metadata')

	if image.at('ext')! == v('jpeg') {
		image.set('ext', 'jpg')
	} else if image.at('is_animated')!.truthy() && x.mp4 && image.at('ext')! == v('gif') {
		image.set('ext', 'mp4')
	}

	url := 'https://i.imgur.com/${image.at('id')!}.${image.at('ext')!}'
	image.set('url', url)
	image.set('date', dt.parse_iso(image.at('created_at')!))
	image.set('_http_validate', value.func('_validate', fn (args []Value) !Value {
		return v(!args[0].get('history').truthy()
			|| !args[0].get('url').str().ends_with('/removed.png'))
	}))
	text.nameext_from_url(url, image)

	return url
}

// queue sends an item of a list to the extractor for it: a loop of upstream's _items_queue().
fn (mut x Imgur) queue(item Value) ! {
	id := item.at('id')!.str()
	if item.at('is_album')!.truthy() {
		item.set('_extractor', 'ImgurAlbumExtractor')
		x.yield_queue('https://imgur.com/a/' + id, item)!
	} else {
		item.set('_extractor', 'ImgurImageExtractor')
		x.yield_queue('https://imgur.com/' + id, item)!
	}
}

// delete_ad removes the metadata of advertisements.
fn delete_ad(post Value) {
	if post.has('ad_url') {
		post.delete('ad_url')
		post.delete('ad_type')
	}
}

struct ImgurImage {
	Imgur
}

fn (mut x ImgurImage) items() ! {
	image := x.api.image(x.key)!

	delete_ad(image)

	image.update(image.at('media')!.idx(0)!)
	image.delete('media')
	url := x.prepare(image)!
	x.yield_directory(image)!
	x.yield_url(url, image)!
}

struct ImgurAlbum {
	Imgur
}

fn (mut x ImgurAlbum) items() ! {
	album := x.api.album(x.key)!

	if !album.has('media') {
		return
	}
	images := album.pop('media')
	count := images.len()
	album.set('date', dt.parse_iso(album.at('created_at')!))

	delete_ad(album)

	for i, image in images.iter()! {
		url := x.prepare(image)!
		image.set('num', i + 1)
		image.set('count', count)
		image.set('album', album)
		x.yield_directory(image)!
		x.yield_url(url, image)!
	}
}

struct ImgurGallery {
	Imgur
}

fn (mut x ImgurGallery) items() ! {
	if x.api.gallery(x.key)!.at('is_album')!.truthy() {
		x.yield_queue('${x.root}/a/${x.key}', v({
			'_extractor': 'ImgurAlbumExtractor'
		}))!
	} else {
		x.yield_queue('${x.root}/${x.key}', v({
			'_extractor': 'ImgurImageExtractor'
		}))!
	}
}

struct ImgurUser {
	Imgur
}

fn (mut x ImgurUser) items() ! {
	x.api.account_submissions(x.key, fn [mut x] (item Value) ! {
		x.queue(item)!
	})!
}

struct ImgurFavorite {
	Imgur
}

fn (mut x ImgurFavorite) items() ! {
	x.api.account_favorites(x.key, fn [mut x] (item Value) ! {
		x.queue(item)!
	})!
}

struct ImgurFavoriteFolder {
	Imgur
}

fn (mut x ImgurFavoriteFolder) items() ! {
	x.api.account_favorites_folder(x.key, x.group(1), fn [mut x] (item Value) ! {
		x.queue(item)!
	})!
}

struct ImgurMe {
	Imgur
}

fn (mut x ImgurMe) items() ! {
	if !x.cookies_check(['accesstoken']) {
		x.log.error("'accesstoken' cookie required")
	}

	queue := fn [mut x] (item Value) ! {
		x.queue(item)!
	}
	if x.group(0) != '' {
		x.api.accounts_me_hiddenalbums(queue)!
	} else {
		x.api.accounts_me_allposts(queue)!
	}
}

struct ImgurSubreddit {
	Imgur
}

fn (mut x ImgurSubreddit) items() ! {
	x.api.gallery_subreddit(x.key, fn [mut x] (item Value) ! {
		x.queue(item)!
	})!
}

struct ImgurTag {
	Imgur
}

fn (mut x ImgurTag) items() ! {
	x.api.gallery_tag(x.key, fn [mut x] (item Value) ! {
		x.queue(item)!
	})!
}

struct ImgurSearch {
	Imgur
}

fn (mut x ImgurSearch) items() ! {
	key := text.unquote(x.key.replace('+', ' '))
	x.api.gallery_search(key, fn [mut x] (item Value) ! {
		x.queue(item)!
	})!
}

// ImgurApi is an interface for the Imgur API.
//
// Ref: https://apidocs.imgur.com/
struct ImgurApi {
	client_id string
	headers   map[string]string
mut:
	extractor &extractor.Extractor = unsafe { nil }
}

fn new_api(mut x extractor.Extractor) ImgurApi {
	client_id := x.config('client-id').or_(v('546c25a59c58ad7')).str()
	return ImgurApi{
		extractor: x.base()
		client_id: client_id
		headers:   {
			'Authorization': 'Client-ID ' + client_id
		}
	}
}

fn (mut a ImgurApi) account_submissions(account string, emit Emit) ! {
	a.pagination('/3/account/${account}/submissions', value.none_, '', emit)!
}

fn (mut a ImgurApi) account_favorites(account string, emit Emit) ! {
	a.pagination('/3/account/${account}/gallery_favorites', value.none_, '', emit)!
}

fn (mut a ImgurApi) account_favorites_folder(account string, folder_id string, emit Emit) ! {
	a.pagination_v2('/3/account/${account}/folders/${folder_id}/favorites', value.new_dict(), emit)!
}

fn (mut a ImgurApi) accounts_me_allposts(emit Emit) ! {
	a.pagination_v2('/post/v1/accounts/me/all_posts', value.dict({
		'include': v('media,tags,account')
		'page':    v(1)
		'sort':    v('-created_at')
	}), emit)!
}

fn (mut a ImgurApi) accounts_me_hiddenalbums(emit Emit) ! {
	a.pagination_v2('/post/v1/accounts/me/hidden_albums', value.dict({
		'include': v('media,tags,account')
		'page':    v(1)
		'sort':    v('-created_at')
	}), emit)!
}

fn (mut a ImgurApi) gallery_search(query string, emit Emit) ! {
	a.pagination('/3/gallery/search', v({
		'q': query
	}), '', emit)!
}

fn (mut a ImgurApi) gallery_subreddit(subreddit string, emit Emit) ! {
	a.pagination('/3/gallery/r/' + subreddit, value.none_, '', emit)!
}

fn (mut a ImgurApi) gallery_tag(tag string, emit Emit) ! {
	a.pagination('/3/gallery/t/' + tag, value.none_, 'items', emit)!
}

fn (mut a ImgurApi) image(image_hash string) !Value {
	return a.call('/post/v1/media/' + image_hash, v({
		'include': 'media,tags,account'
	}), a.headers)!
}

fn (mut a ImgurApi) album(album_hash string) !Value {
	return a.call('/post/v1/albums/' + album_hash, v({
		'include': 'media,tags,account'
	}), a.headers)!
}

fn (mut a ImgurApi) gallery(gallery_hash string) !Value {
	return a.call('/post/v1/posts/' + gallery_hash, value.none_, a.headers)!
}

fn (mut a ImgurApi) call(endpoint string, params Value, headers map[string]string) !Value {
	for {
		if data := a.extractor.request_json('https://api.imgur.com' + endpoint,
			params:  params
			headers: headers
		)
		{
			return data
		} else {
			exc := exception.get(err) or { return err }
			if !exc.kind.is_a(.http) || exc.status !in [403, 429]
				|| !exc.response.content()!.bytestr().contains('capacity') {
				return err
			}
		}
		a.extractor.wait(seconds: 600)!
	}
	return value.none_
}

fn (mut a ImgurApi) pagination(endpoint string, params Value, key string, emit Emit) ! {
	mut num := 0

	for {
		mut data := a.call('${endpoint}/${num}', params, a.headers)!.at('data')!
		if key != '' {
			data = data.at(key)!
		}
		if !data.truthy() {
			return
		}
		for item in data.iter()! {
			emit(item)!
		}
		num++
	}
}

fn (mut a ImgurApi) pagination_v2(endpoint string, params Value, emit Emit) ! {
	params.set('client_id', a.client_id)
	params.setdefault('page', 0)
	params.setdefault('sort', 'newest')
	headers := {
		'Origin': 'https://imgur.com'
	}

	for {
		mut data := a.call(endpoint, params, headers)!
		if data.has('data') {
			data = data.at('data')!
		}
		if !data.truthy() {
			return
		}
		for item in data.iter()! {
			emit(item)!
		}

		params.set('page', params.at('page')!.int() + 1)
	}
}
