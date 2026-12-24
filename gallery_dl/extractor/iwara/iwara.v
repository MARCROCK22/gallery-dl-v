// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.iwara.tv/
module iwara

import crypto.sha1
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.|ecchi\.)?iwara\.(tv|ai)'

// site is what the classes have in common.
const site = Class{
	category:      'iwara'
	directory_fmt: ['{category}', '{user[name]}']
	filename_fmt:  '{date} {id} {title[:200]} {filename}.{extension}'
	archive_fmt:   '{type} {user[name]} {id} {file_id}'
	root:          'https://www.iwara.tv'
}

pub const classes = [
	Class{
		...site
		name:        'IwaraUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + '/profile/([^/?#]+)/?\$'
		example:     'https://www.iwara.tv/profile/USERNAME'
		new:         fn () Site {
			return &IwaraUser{}
		}
	},
	Class{
		...site
		name:        'IwaraUserImagesExtractor'
		subcategory: 'user-images'
		pattern:     base_pattern + r'/profile/([^/?#]+)/images(?:\?([^#]+))?'
		example:     'https://www.iwara.tv/profile/USERNAME/images'
		new:         fn () Site {
			return &IwaraUserImages{}
		}
	},
	Class{
		...site
		name:        'IwaraUserVideosExtractor'
		subcategory: 'user-videos'
		pattern:     base_pattern + r'/profile/([^/?#]+)/videos(?:\?([^#]+))?'
		example:     'https://www.iwara.tv/profile/USERNAME/videos'
		new:         fn () Site {
			return &IwaraUserVideos{}
		}
	},
	Class{
		...site
		name:        'IwaraUserPlaylistsExtractor'
		subcategory: 'user-playlists'
		pattern:     base_pattern + r'/profile/([^/?#]+)/playlists(?:\?([^#]+))?'
		example:     'https://www.iwara.tv/profile/USERNAME/playlists'
		new:         fn () Site {
			return &IwaraUserPlaylists{}
		}
	},
	Class{
		...site
		name:        'IwaraFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/profile/([^/?#]+)/following'
		example:     'https://www.iwara.tv/profile/USERNAME/following'
		new:         fn () Site {
			return &IwaraFollowing{}
		}
	},
	Class{
		...site
		name:        'IwaraFollowersExtractor'
		subcategory: 'followers'
		pattern:     base_pattern + '/profile/([^/?#]+)/followers'
		example:     'https://www.iwara.tv/profile/USERNAME/followers'
		new:         fn () Site {
			return &IwaraFollowers{}
		}
	},
	Class{
		...site
		name:        'IwaraImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + '/image/([^/?#]+)'
		example:     'https://www.iwara.tv/image/ID'
		new:         fn () Site {
			return &IwaraImage{}
		}
	},
	Class{
		...site
		name:        'IwaraVideoExtractor'
		subcategory: 'video'
		pattern:     base_pattern + '/video/([^/?#]+)'
		example:     'https://www.iwara.tv/video/ID'
		new:         fn () Site {
			return &IwaraVideo{}
		}
	},
	Class{
		...site
		name:        'IwaraPlaylistExtractor'
		subcategory: 'playlist'
		pattern:     base_pattern + '/playlist/([^/?#]+)'
		example:     'https://www.iwara.tv/playlist/ID'
		new:         fn () Site {
			return &IwaraPlaylist{}
		}
	},
	Class{
		...site
		name:        'IwaraFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     base_pattern + '/favorites(?:/(image|video)s)?'
		example:     'https://www.iwara.tv/favorites/videos'
		new:         fn () Site {
			return &IwaraFavorite{}
		}
	},
	Class{
		...site
		name:        'IwaraSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search\?([^#]+)'
		example:     'https://www.iwara.tv/search?query=QUERY&type=TYPE'
		new:         fn () Site {
			return &IwaraSearch{}
		}
	},
	Class{
		...site
		name:        'IwaraTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'/(image|video)s(?:\?([^#]+))?'
		example:     'https://www.iwara.tv/videos?tags=TAGS'
		new:         fn () Site {
			return &IwaraTag{}
		}
	},
]

// Iwara is the base of the iwara.tv extractors.
struct Iwara {
	extractor.Extractor
mut:
	api     &IwaraAPI = unsafe { nil }
	embeds  bool
	formats []Value // of the 'format' option
}

fn (mut x Iwara) init() ! {
	x.root = 'https://www.iwara.' + x.group(0)
	x.api = new_api(mut x)!

	x.embeds = x.config('embeds', v(false)).truthy()
	fmts := x.config('format')
	if fmts.truthy() {
		x.formats = if fmts.is_str() {
			v(text.lower(fmts.s.replace(' ', '')).split(',')).arr()
		} else if fmts.is_list() {
			fmts.arr()
		} else {
			[v(fmts.str())]
		}
	}
}

// items_image sends the files of the images that `images` emits. `user` is None when every image has
// its own.
fn (mut x Iwara) items_image(images fn (Emit) !, user Value) ! {
	images(fn [mut x, user] (item Value) ! {
		// could extract 'date_favorited' here
		mut image := if item.has('image') { item.at('image')! } else { item }
		// a list, so that the image of the API is there after an error
		current := v([image])
		group_info := x.image_info(current, user) or {
			failure := err
			if exception.is_a(failure, .control) {
				return failure
			}
			image = current.idx(0)!
			x.status |= 1
			x.log.error('Failed to process image ${image.at('id')!} (${exception.name(failure)}: ${failure.msg()})')
			return
		}
		files := current.idx(0)!.at('files')!

		group_info.set('type', 'image')
		group_info.set('count', files.len())
		x.yield_directory(group_info)!
		for num, file in files.iter()! {
			file_info := x.extract_media_info(file, file)!
			file_id := file_info.at('file_id')!
			url := 'https://i.iwara.tv/image/original/${file_id}/${file_id}.${file_info.at('extension')!}'
			data := file_info.merge(group_info)
			data.set('num', num + 1)
			x.yield_url(url, data)!
		}
	})!
}

// image_info is the metadata of the image in the list `current`, where it puts the one of the API if
// it needs that.
fn (mut x Iwara) image_info(current Value, user Value) !Value {
	mut image := current.idx(0)!
	if !image.is_dict() {
		return value.new_error('AttributeError', "'${image.type_name()}' object has no attribute 'get'")
	}
	if !image.get('files').truthy() {
		image = x.api.image(image.at('id')!.to_str()!)!
		current.set_idx(0, image)!
		image.at('files')!
	}

	group_info := x.extract_media_info(image, value.none_)!
	group_info.set('user', if user.is_none() { x.extract_user_info(image)! } else { user })
	return group_info
}

// items_video sends the files of the videos that `videos` emits.
fn (mut x Iwara) items_video(videos fn (Emit) !, user Value) ! {
	videos(fn [mut x, user] (item Value) ! {
		mut video := if item.has('video') { item.at('video')! } else { item }
		current := v([video])
		info := x.video_info(current, user) or {
			failure := err
			if exception.is_a(failure, .control) {
				return failure
			}
			video = current.idx(0)!
			x.status |= 1
			x.log.traceback(failure)
			x.log.error('Failed to process video ${video.at('id')!} (${exception.name(failure)}: ${failure.msg()})')
			return
		}
		if info.is_none() {
			return
		}
		download_url := current.idx(1)!.str()

		x.yield_directory(info)!
		x.yield_url(download_url, info)!
	})!
}

// video_info is the metadata of the video in the list `current`, as in image_info(), or None if it is
// an embed that is not wanted. It adds the URL of the download to the list.
fn (mut x Iwara) video_info(current Value, user Value) !Value {
	mut video := current.idx(0)!
	if !video.is_dict() {
		return value.new_error('AttributeError', "'${video.type_name()}' object has no attribute 'get'")
	}

	mut info := value.none_
	embed := video.get('embedUrl')
	if embed.truthy() {
		if !x.embeds {
			x.log.warning('${video.at('id')!}: Skipping embed')
			return value.none_
		}
		current.push('ytdl:' + embed.to_str()!)
		info = x.extract_media_info(video, video)!
		info.set('format', 'embed')
	} else {
		if !video.has('fileUrl') {
			video = x.api.video(video.at('id')!.to_str()!)!
			current.set_idx(0, video)!
		}

		source := x.extract_video_source(x.api.source(video.at('fileUrl')!)!)!
		src := source.at('src')!
		if !src.is_dict() {
			return value.new_error('AttributeError', "'${src.type_name()}' object has no attribute 'get'")
		}
		download_url := 'https:' + src.get('download').to_str()!
		current.push(download_url)

		info = x.extract_media_info(video, video.get('file').or_(new_dict()))!
		info.set('format', source.get('name'))
		info.set('_fallback', fallback_video(download_url))
	}
	info.set('num', 1)
	info.set('count', 1)
	info.set('user', if user.is_none() { x.extract_user_info(video)! } else { user })
	return info
}

// fallback_video is the URLs of a video on the other servers.
fn fallback_video(url string) []string {
	mut sub, _, path := text.partition(url[5..], '.')
	// upstream does not remove the colon in front of the slashes, so that this is never one of the
	// servers, and the URL itself is tried again
	sub = sub.trim_left('/')
	return ['mikoto', 'hime', 'himeko', 'yuko'].filter(it != sub).map('https://${it}.${path}')
}

// items_user sends the profiles of the users that `users` emits, or that they have at `key`.
fn (mut x Iwara) items_user(users fn (Emit) !, key string) ! {
	base := x.root + '/profile/'
	users(fn [mut x, key, base] (item Value) ! {
		user := if key != '' { item.at(key)! } else { item }
		username := user.at('username')!
		if username.is_none() {
			return
		}
		user.set('type', 'user')
		user.set('_extractor', 'IwaraUserExtractor')
		x.yield_queue(base + username.to_str()!, user)!
	})!
}

fn (mut x Iwara) items_by_type(type_ string, results fn (Emit) !) ! {
	match type_ {
		'image' { x.items_image(results, value.none_)! }
		'video' { x.items_video(results, value.none_)! }
		'user' { x.items_user(results, '')! }
		else { return exception.abort("Unsupported result type '${type_}'") }
	}
}

// extract_media_info is the metadata of an image or video, and that of its file, unless `file_info` is
// None.
fn (mut x Iwara) extract_media_info(item Value, file_info Value) !Value {
	tags := new_list()
	for tag in item.get('tags').or_(new_list()).iter()! {
		tags.push(tag.at('id')!)
	}
	info := dict({
		'id':           item.at('id')!
		'slug':         item.get('slug')
		'rating':       item.get('rating')
		'likes':        item.get('numLikes')
		'views':        item.get('numViews')
		'comments':     item.get('numComments')
		'tags':         tags
		'title':        v(stripped(item.get('title'))!)
		'description':  v(stripped(item.get('body'))!)
		'date':         v(dt.parse_iso(item.get('createdAt')))
		'date_updated': v(dt.parse_iso(item.get('updatedAt')))
	})

	if !file_info.is_none() {
		filename, _, extension := text.rpartition(file_info.get_or('name', '').as_str('rpartition')!,
			'.')

		info.set('file_id', file_info.get('id'))
		info.set('filename', filename)
		info.set('extension', extension)
		info.set('file_date', dt.parse_iso(file_info.get('createdAt')))
		info.set('file_date_updated', dt.parse_iso(file_info.get('updatedAt')))
		info.set('mime', file_info.get('mime'))
		info.set('size', file_info.get('size'))
		info.set('width', file_info.get('width'))
		info.set('height', file_info.get('height'))
		info.set('duration', file_info.get('duration'))
		info.set('type', file_info.get('type'))
	}

	return info
}

fn stripped(x Value) !string {
	return if x.truthy() { text.strip(x.as_str('strip')!) } else { '' }
}

fn (mut x Iwara) extract_user_info(profile Value) !Value {
	user := profile.get('user').or_(new_dict())
	return dict({
		'id':          user.get('id')
		'name':        user.get('username')
		'nick':        v(text.strip(user.get('name').as_str('strip')!))
		'status':      user.get('status')
		'role':        user.get('role')
		'premium':     user.get('premium')
		'date':        v(dt.parse_iso(user.get('createdAt')))
		'description': profile.get('body')
	})
}

fn (mut x Iwara) extract_video_source(sources Value) !Value {
	if x.formats.len > 0 {
		return x.extract_video_source_custom(sources)!
	}

	if !sources.is_list() {
		return value.new_error('AttributeError', "'${sources.type_name()}' object has no attribute 'sort'")
	}
	// the first of those with the highest quality
	mut best := sources.idx(0)!
	for source in sources.arr() {
		if sort_formats(source) > sort_formats(best) {
			best = source
		}
	}
	return best
}

fn (mut x Iwara) extract_video_source_custom(sources Value) !Value {
	fmts := new_dict()
	for source in sources.iter()! {
		name := source.get('name')
		if source.get('src').truthy() && name.truthy() {
			fmts.set(text.lower(name.as_str('lower')!), source)
		}
	}

	for fmt in x.formats {
		if fmt.is_str() && fmts.has(fmt.s) {
			return fmts.at(fmt.s)!
		}
	}
	x.log.warning('Requested format(s) not available')
	return value.none_
}

fn (mut x Iwara) profile() !Value {
	username := x.group(1)
	return x.cache('iwara.profile-${username}', fn [mut x, username] () !Value {
		return x.api.profile(username)!
	})!
}

// user_params are the metadata of the user of a URL, and the parameters to search for what is from
// them.
fn (mut x Iwara) user_params() !(Value, Value) {
	params := text.parse_query(x.group(2))
	profile := x.profile()!
	params.set('user', profile.at('user', 'id')!)
	return x.extract_user_info(profile)!, params
}

fn sort_formats(fmt Value) i64 {
	name := fmt.get('name')
	return if !fmt.get('src').truthy() {
		i64(0)
	} else if name == v('Source') {
		i64(99999)
	} else {
		text.parse_int(name)
	}
}

// IwaraUser are iwara.tv profile pages.
struct IwaraUser {
	Iwara
}

fn (mut x IwaraUser) items() ! {
	tld, user := x.group(0), x.group(1)
	base := '${x.root[..x.root.len - 2]}${tld}/profile/${user}/'
	x.dispatch_extractors([
		['IwaraUserImagesExtractor', base + 'images'],
		['IwaraUserVideosExtractor', base + 'videos'],
		['IwaraUserPlaylistsExtractor', base + 'playlists'],
	], default: ['user-images', 'user-videos'])!
}

struct IwaraUserImages {
	Iwara
}

fn (mut x IwaraUserImages) items() ! {
	user, params := x.user_params()!
	x.items_image(fn [mut x, params] (emit Emit) ! {
		x.api.images(params, emit)!
	}, user)!
}

struct IwaraUserVideos {
	Iwara
}

fn (mut x IwaraUserVideos) items() ! {
	user, params := x.user_params()!
	x.items_video(fn [mut x, params] (emit Emit) ! {
		x.api.videos(params, emit)!
	}, user)!
}

struct IwaraUserPlaylists {
	Iwara
}

fn (mut x IwaraUserPlaylists) items() ! {
	base := x.root + '/playlist/'

	_, params := x.user_params()!
	x.api.playlists(params, fn [mut x, base] (playlist Value) ! {
		playlist.set('type', 'playlist')
		playlist.set('_extractor', 'IwaraPlaylistExtractor')
		url := base + playlist.at('id')!.to_str()!
		x.yield_queue(url, playlist)!
	})!
}

struct IwaraFollowing {
	Iwara
}

fn (mut x IwaraFollowing) items() ! {
	uid := x.profile()!.at('user', 'id')!
	x.items_user(fn [mut x, uid] (emit Emit) ! {
		x.api.user_following(uid.str(), emit)!
	}, 'user')!
}

struct IwaraFollowers {
	Iwara
}

fn (mut x IwaraFollowers) items() ! {
	uid := x.profile()!.at('user', 'id')!
	x.items_user(fn [mut x, uid] (emit Emit) ! {
		x.api.user_followers(uid.str(), emit)!
	}, 'follower')!
}

// IwaraImage are individual iwara.tv image pages.
struct IwaraImage {
	Iwara
}

fn (mut x IwaraImage) items() ! {
	image := x.api.image(x.group(1))!
	x.items_image(fn [image] (emit Emit) ! {
		emit(image)!
	}, value.none_)!
}

// IwaraVideo are individual iwara.tv videos.
struct IwaraVideo {
	Iwara
}

fn (mut x IwaraVideo) items() ! {
	video := x.api.video(x.group(1))!
	x.items_video(fn [video] (emit Emit) ! {
		emit(video)!
	}, value.none_)!
}

// IwaraPlaylist are individual iwara.tv playlist pages.
struct IwaraPlaylist {
	Iwara
}

fn (mut x IwaraPlaylist) items() ! {
	x.items_video(fn [mut x] (emit Emit) ! {
		x.api.playlist(x.group(1), emit)!
	}, value.none_)!
}

struct IwaraFavorite {
	Iwara
}

fn (mut x IwaraFavorite) items() ! {
	type_ := if x.group(1) != '' { x.group(1) } else { 'vidoo' }
	x.api.check_favorites()!
	x.items_by_type(type_, fn [mut x, type_] (emit Emit) ! {
		x.api.favorites(type_, emit)!
	})!
}

// IwaraSearch are iwara.tv search pages.
struct IwaraSearch {
	Iwara
}

fn (mut x IwaraSearch) items() ! {
	params := text.parse_query(x.group(1))
	mut type_ := params.get('type').or_(v('videos')).str()
	if !type_.ends_with('s') {
		type_ += 's'
	}
	query := params.get('query')
	x.kwdict.set('search_tags', query)
	x.items_by_type(type_[..type_.len - 1], fn [mut x, type_, query] (emit Emit) ! {
		x.api.search(type_, query, emit)!
	})!
}

// IwaraTag is an iwara.tv tag search.
struct IwaraTag {
	Iwara
}

fn (mut x IwaraTag) items() ! {
	type_ := x.group(1)
	params := text.parse_query(x.group(2))
	x.kwdict.set('search_tags', params.get('tags'))
	x.items_by_type(type_, fn [mut x, type_, params] (emit Emit) ! {
		x.api.media(type_, params, emit)!
	})!
}

const api_root = 'https://apiq.iwara.tv'

// IwaraAPI is an interface for the Iwara API.
@[heap]
struct IwaraAPI {
	username string
	password util.Secret
mut:
	extractor &extractor.Extractor
	headers   Value
}

fn new_api(mut x Iwara) !&IwaraAPI {
	username, password := x.get_auth_info()!
	return &IwaraAPI{
		extractor: x.base()
		headers:   dict({
			'Content-Type': v('application/json')
			'X-Site':       v(x.root[8..])
		})
		username:  username
		password:  password
	}
}

fn (mut a IwaraAPI) image(image_id string) !Value {
	endpoint := '/image/' + image_id
	return a.call(endpoint, value.none_)!
}

fn (mut a IwaraAPI) video(video_id string) !Value {
	endpoint := '/video/' + video_id
	return a.call(endpoint, value.none_)!
}

fn (mut a IwaraAPI) playlist(playlist_id string, emit Emit) ! {
	endpoint := '/playlist/' + playlist_id
	a.pagination(endpoint, new_dict(), emit)!
}

fn (mut a IwaraAPI) detail(media Value) !Value {
	endpoint := '/${media.at('type')!}/${media.at('id')!}'
	return a.call(endpoint, value.none_)!
}

fn (mut a IwaraAPI) images(params Value, emit Emit) ! {
	endpoint := '/images'
	params.setdefault('rating', 'all')
	a.pagination(endpoint, params, emit)!
}

fn (mut a IwaraAPI) videos(params Value, emit Emit) ! {
	endpoint := '/videos'
	params.setdefault('rating', 'all')
	a.pagination(endpoint, params, emit)!
}

fn (mut a IwaraAPI) playlists(params Value, emit Emit) ! {
	endpoint := '/playlists'
	a.pagination(endpoint, params, emit)!
}

fn (mut a IwaraAPI) media(type_ string, params Value, emit Emit) ! {
	endpoint := '/${type_}s'
	params.setdefault('rating', 'all')
	a.pagination(endpoint, params, emit)!
}

// check_favorites is the part of favorites() that comes before its first request.
fn (a &IwaraAPI) check_favorites() ! {
	if a.username == '' {
		return exception.auth_required(['username & password'], resource: 'your favorites')
	}
}

fn (mut a IwaraAPI) favorites(type_ string, emit Emit) ! {
	endpoint := '/favorites/${type_}s'
	a.pagination(endpoint, new_dict(), emit)!
}

fn (mut a IwaraAPI) search(type_ string, query Value, emit Emit) ! {
	endpoint := '/search'
	params := dict({
		'type':  v(type_)
		'query': query
	})
	a.pagination(endpoint, params, emit)!
}

fn (mut a IwaraAPI) profile(username string) !Value {
	endpoint := '/profile/' + username
	return a.call(endpoint, value.none_)!
}

fn (mut a IwaraAPI) user_following(user_id string, emit Emit) ! {
	endpoint := '/user/${user_id}/following'
	a.pagination(endpoint, new_dict(), emit)!
}

fn (mut a IwaraAPI) user_followers(user_id string, emit Emit) ! {
	endpoint := '/user/${user_id}/followers'
	a.pagination(endpoint, new_dict(), emit)!
}

fn (mut a IwaraAPI) source(file_url_ Value) !Value {
	file_url := file_url_.as_str('partition')!
	base, _, query := text.partition(file_url, '?')
	expires := text.extr(query, 'expires=', '&')
	if expires == '' {
		return value.tuple([])
	}
	_, _, file_id := text.rpartition(base, '/')
	sha_postfix := 'mSvL05GfEmeEmsEYfGCnVpEjYgTJraJN'
	sha_key := '${file_id}_${expires}_${sha_postfix}'
	hash := sha1.hexhash(sha_key)
	headers := a.headers.merge(dict({
		'X-Version': v(hash)
	}))
	return a.extractor.request_json(file_url, headers: headers)!
}

fn (mut a IwaraAPI) authenticate() ! {
	if a.username == '' {
		return
	}
	a.headers.set('Authorization', a.extractor.cache('iwara._authenticate_impl-${a.username}', fn [mut a] () !Value {
		return a.authenticate_impl(a.username)!
	},
		exp: 3600
		mem: false
	)!)
}

fn (mut a IwaraAPI) authenticate_impl(username string) !Value {
	mut refresh_token := a.extractor.cache('iwara._refresh_token_cache-${username}', fn () !Value {
		return value.none_
	},
		exp: 28 * 86400
		mem: false
	)!
	if refresh_token.is_none() {
		a.extractor.log.info('Logging in as ${username}')

		url := api_root + '/user/login'
		json := dict({
			'email':    v(username)
			'password': v(a.password.str())
		})
		data := a.extractor.request_json(url,
			method:   'POST'
			headers:  a.headers
			json:     json
			expected: [400]
		)!

		refresh_token = data.get('token')
		if !refresh_token.truthy() {
			a.extractor.log.debug(data.str())
			return exception.authentication(message(data))
		}
		a.extractor.cache_update('iwara._refresh_token_cache-${username}', refresh_token,
			exp: 28 * 86400
		)
	}

	a.extractor.log.info('Refreshing access token for ${username}')

	url := api_root + '/user/token'
	headers := a.headers.merge(dict({
		'Authorization': v('Bearer ' + refresh_token.to_str()!)
	}))
	data := a.extractor.request_json(url, method: 'POST', headers: headers, fatal: .no)!

	access_token := data.get('accessToken')
	if !access_token.truthy() {
		a.extractor.log.debug(data.str())
		return exception.authentication(message(data))
	}
	return v('Bearer ' + access_token.to_str()!)
}

// message is what the API says about an error, or '' for the default message.
fn message(data Value) string {
	msg := data.get('message')
	return if msg.truthy() { msg.str() } else { '' }
}

fn (mut a IwaraAPI) call(endpoint string, params Value) !Value {
	url := api_root + endpoint
	a.authenticate()!
	data := a.extractor.request_json(url, params: params, headers: a.headers)!

	if data.is_none() {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}
	if data.has('message') && data.at('message')! == v('errors.differentSite') {
		a.extractor.log.debug(data.str())
		root := a.extractor.root
		a.headers.set('X-Site', root[8..root.len - 2] +
			value.slice(data.at('siteId')!.to_str()!, -2))
		a.authenticate()!
		return a.extractor.request_json(url, params: params, headers: a.headers)!
	}

	return data
}

fn (mut a IwaraAPI) pagination(endpoint string, params Value, emit Emit) ! {
	limit := 50
	mut page := 0
	params.set('page', page)
	params.set('limit', limit)

	for {
		data := a.call(endpoint, params)!

		results := data.get('results')
		if !results.truthy() {
			break
		}
		for result in results.iter()! {
			emit(result)!
		}

		if results.len() < limit {
			break
		}
		page++
		params.set('page', page)
	}
}
