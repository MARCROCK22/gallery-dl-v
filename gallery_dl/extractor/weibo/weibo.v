// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.weibo.com/
module weibo

import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.dt
import gallery_dl.http
import gallery_dl.random
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.|m\.)?weibo\.c(?:om|n)'

// site is what the classes have in common.
const site = Class{
	category:         'weibo'
	directory_fmt:    ['{category}', '{user[screen_name]}']
	filename_fmt:     '{status[id]}_{num:>02}.{extension}'
	archive_fmt:      '{status[id]}_{num}'
	root:             'https://weibo.com'
	cookies_domain:   '.weibo.com'
	request_interval: '1.0-2.0'
}

pub const classes = [
	Class{
		...site
		name:        'WeiboUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?(?:\$|#)'
		example:     'https://weibo.com/USER'
		new:         fn () Site {
			return &WeiboUser{}
		}
	},
	Class{
		...site
		name:        'WeiboHomeExtractor'
		subcategory: 'home'
		pattern:     base_pattern + r'/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?\?tabtype=home'
		example:     'https://weibo.com/USER?tabtype=home'
		new:         fn () Site {
			return &WeiboHome{}
		}
	},
	Class{
		...site
		name:        'WeiboFeedExtractor'
		subcategory: 'feed'
		pattern:     base_pattern + r'/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?\?tabtype=feed'
		example:     'https://weibo.com/USER?tabtype=feed'
		new:         fn () Site {
			return &WeiboFeed{}
		}
	},
	Class{
		...site
		name:        'WeiboVideosExtractor'
		subcategory: 'videos'
		pattern:     base_pattern + r'/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?\?tabtype=video'
		example:     'https://weibo.com/USER?tabtype=video'
		new:         fn () Site {
			return &WeiboVideos{}
		}
	},
	Class{
		...site
		name:        'WeiboNewvideoExtractor'
		subcategory: 'newvideo'
		pattern:     base_pattern + r'/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?\?tabtype=newVideo'
		example:     'https://weibo.com/USER?tabtype=newVideo'
		new:         fn () Site {
			return &WeiboNewvideo{}
		}
	},
	Class{
		...site
		name:        'WeiboArticleExtractor'
		subcategory: 'article'
		pattern:     base_pattern + r'/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?\?tabtype=article'
		example:     'https://weibo.com/USER?tabtype=article'
		new:         fn () Site {
			return &WeiboArticle{}
		}
	},
	Class{
		...site
		name:        'WeiboAlbumExtractor'
		subcategory: 'album'
		pattern:     base_pattern + r'/(?:(u|n|p(?:rofile)?)/)?([^/?#]+)(?:/home)?\?tabtype=album(?:[:_-]([^&#]+))?'
		example:     'https://weibo.com/USER?tabtype=album'
		new:         fn () Site {
			return &WeiboAlbum{}
		}
	},
	Class{
		...site
		name:        'WeiboStatusExtractor'
		subcategory: 'status'
		pattern:     base_pattern + r'/(detail|status|\d+)/(\w+)'
		example:     'https://weibo.com/detail/12345'
		new:         fn () Site {
			return &WeiboStatus{}
		}
	},
]

const cookies_names = ['SUB', 'SUBP']

// Weibo is the base of the weibo extractors.
struct Weibo {
	extractor.Extractor
mut:
	prefix          string
	user            string
	livephoto       bool
	livephoto_video bool
	retweets        Value
	longtext        bool
	videos          bool
	movies          bool
	likes           bool
	gifs            bool
	gifs_video      bool
	logged_in       bool
}

fn (mut x Weibo) setup() ! {
	x.prefix = x.group(0)
	x.user = x.group(1)
}

fn (mut x Weibo) init() ! {
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		return x.request_(url, a)!
	}

	livephoto := x.config('livephoto', v(true))
	x.livephoto = livephoto.truthy()
	x.livephoto_video = livephoto == v('video')
	x.retweets = x.config('retweets', v(false))
	x.longtext = x.config('text', v(false)).truthy()
	x.videos = x.config('videos', v(true)).truthy()
	x.movies = x.config('movies', v(false)).truthy()
	x.likes = x.config('likes', v(false)).truthy()
	gifs := x.config('gifs', v(true))
	x.gifs = gifs.truthy()
	x.gifs_video = gifs == v('video')

	cached := x.cache('weibo._cookie_cache', fn () !Value {
		return value.none_
	}, exp: 365 * 86400, mem: false)!
	if cached.is_none() {
		x.logged_in = x.cookies_check(cookies_names, domain: x.cookies_domain)
		return
	}

	domain := x.cookies_domain
	mut cookies := map[string]http.Cookie{}
	for c in util.cookiestxt_load(cached.str())! {
		if c.domain == domain {
			cookies[c.name] = c
		}
	}
	for cookie in x.cookies.all() {
		if cookie.domain == domain && cookie.name in cookies {
			cookies.delete(cookie.name)
			if cookies.len == 0 {
				x.logged_in = true
				return
			}
		}
	}

	x.logged_in = false
	for _, cookie in cookies {
		x.cookies.set_cookie(cookie)
	}
}

fn (mut x Weibo) request_(url string, a RequestArgs) !&http.Response {
	response := x.base_request(url, a)!

	if response.history.len > 0 {
		if response.url.contains('login.sina.com') {
			return exception.abort('HTTP redirect to login page (${response.url.all_before('?')})')
		}
		if response.url.contains('passport.weibo.com') {
			x.sina_visitor_system(response)!
			return x.base_request(url, a)!
		}
	}

	return response
}

// status_items is WeiboExtractor.items(), with the statuses() of a subclass.
fn (mut x Weibo) status_items(statuses fn (Emit) !) ! {
	original_retweets := x.retweets == v('original')
	is_like := re.re(r'\d-\d\d?赞过')

	statuses(fn [mut x, original_retweets, is_like] (status_ Value) ! {
		mut status := status_
		if in_(status, 'ori_mid')! && !x.retweets.truthy() {
			x.log.debug('Skipping ${status.at('id')!} (快转 retweet)')
			return
		}

		files := new_list()
		if status.has('retweeted_status') {
			if !x.retweets.truthy() {
				x.log.debug('Skipping ${status.at('id')!} (retweet)')
				return
			}

			// videos of the original post are in status
			// images of the original post are in status["retweeted_status"]
			x.extract_retweet(status, files)!
			x.extract_status(status.at('retweeted_status')!, files)!

			if original_retweets {
				status = status.at('retweeted_status')!
			}
		} else {
			x.extract_status(status, files)!
		}

		title := status.get('title')
		if title.truthy() {
			if is_like.search(title.get('text').or_(v('')).str()) != none {
				if !x.likes {
					x.log.debug('Skipping ${status.at('id')!} (赞过 like)')
					return
				}
				status.set('like', true)
			} else {
				status.set('like', false)
			}
		} else {
			status.set('like', value.none_)
		}

		if x.longtext && status.get('isLongText').truthy()
			&& status.at('text')!.as_str('endswith')!.ends_with('class="expand">展开</span>') {
			status = x.status_by_id(status.at('id')!.str())!
		}

		status.set('date', dt.parse(status.at('created_at')!, '%a %b %d %H:%M:%S %z %Y'))
		status.set('count', files.len())
		x.yield_directory(status)!

		mut num := 0
		for file in files.arr() {
			file_url := file.at('url')!
			if !file_url.truthy() {
				continue
			}
			mut url := file_url.as_str('startswith')!
			if url.starts_with('http:') {
				url = 'https:' + url[5..]
			}
			if !file.has('filename') {
				text.nameext_from_url(url, file)
				extension := file.at('extension')!
				if extension == v('json') {
					file.set('extension', 'mp4')
				} else if !extension.truthy() {
					query := if i := url.index('?') { url[i + 1..] } else { url }
					params := text.parse_query(query)
					if params.has('livephoto') {
						text.nameext_from_url(params.get('livephoto').str(), file)
					} else {
						file.set('extension', 'mp4')
					}
				}
			}
			if file.at('extension')! == v('m3u8') {
				url = 'ytdl:' + url
				file.set('_ytdl_manifest', 'hls')
				file.set('extension', 'mp4')
			}
			num++
			file.set('status', status)
			file.set('num', num)
			x.yield_url(url, file)!
		}
	})!
}

// in_ is Python's `key in x` for a dict: a TypeError for None.
fn in_(x Value, key string) !bool {
	if x.is_none() {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}
	return x.has(key)
}

fn (mut x Weibo) extract_status(status Value, files Value) ! {
	if in_(status, 'mix_media_info')! {
		for item in status.at('mix_media_info', 'items')!.iter()! {
			type_ := item.get('type')
			if type_ == v('video') {
				if x.videos {
					files.push(x.extract_video(item.at('data', 'media_info')!)!)
				}
			} else if type_ == v('pic') {
				file := item.at('data', 'largest')!.copy()
				file.set('type', 'pic')
				files.push(file)
			} else {
				x.log.warning("Unknown media type '${type_}'")
			}
		}
		return
	}

	pic_ids := status.get('pic_ids')
	if pic_ids.truthy() {
		pics := status.at('pic_infos')!
		for pic_id in pic_ids.iter()! {
			pic := pics.at(pic_id.str())!
			pic_type := pic.get('type')

			mut file := value.none_
			if pic_type == v('gif') && x.gifs {
				if x.gifs_video {
					file = dict({
						'url': pic.at('video')!
					})
				} else {
					file = pic.at('largest')!.copy()
				}
			} else if pic_type == v('livephoto') && x.livephoto {
				if !x.livephoto_video {
					file = pic.at('largest')!.copy()
					file.set('type', 'livephoto')
					files.push(file)
				}
				file = dict({
					'url': pic.at('video')!
				})
			} else {
				file = pic.at('largest')!.copy()
			}
			file.set('type', pic_type)
			files.push(file)
		}
	}

	if status.has('page_info') {
		info := status.at('page_info')!
		if in_(info, 'media_info')! && x.videos {
			if info.get('type') != v('5') || x.movies {
				files.push(x.extract_video(info.at('media_info')!)!)
			} else {
				x.log.debug("${status.at('id')!}: Ignoring 'movie' video")
			}
		}
	}
}

fn (mut x Weibo) extract_retweet(status Value, files Value) ! {
	x.extract_status(status, files)!
	if status.has('url_struct') {
		for item in status.at('url_struct')!.iter()! {
			pics := item.get('pic_infos')
			if pics.truthy() {
				for pic in pics.values() {
					largest := pic.get('largest')
					// Upstream has no copy here: with its 'status', the file is a dict that contains
					// itself, which no JSON encoder can write.
					file := (if largest.truthy() { largest } else { pic.at('large')! }).copy()
					file.set('type', 'pic')
					files.push(file)
				}
			}
		}
	}
}

fn (mut x Weibo) extract_video(info Value) !Value {
	if !info.is_dict() {
		return value.new_error('AttributeError', "'${info.type_name()}' object has no attribute 'get'")
	}
	if info.get('live_status') == v(1) {
		x.log.debug('Skipping ongoing live stream')
		return dict({
			'url': v('')
		})
	}

	video := if media := best_playback(info) {
		media.at('play_info')!.copy()
	} else {
		dict({
			'url': info.get('replay_hd').or_(info.get('stream_url_hd')).or_(info.get('stream_url')).or_(v(''))
		})
	}

	url := video.at('url')!.to_str()!
	if url.contains('//wblive-out.') && text.ext_from_url(url) == '' {
		video.set('url', x.request_location(url) or {
			if !exception.is_a(err, .http) {
				return err
			}
			x.log.warning('${exception.name(err)}: ${err.msg()}')
			''
		})
	}

	video.set('type', 'video')
	return video
}

// best_playback is the first of the entries with the highest quality.
fn best_playback(info Value) !Value {
	mut media := value.none_
	mut quality := value.none_
	for i, m in info.at('playback_list')!.iter()! {
		meta := m.at('meta')!
		if !meta.is_dict() {
			return value.new_error('AttributeError', "'${meta.type_name()}' object has no attribute 'get'")
		}
		index := meta.get_or('quality_index', 0)
		if i == 0 || index.compare(quality)! > 0 {
			media, quality = m, index
		}
	}
	if media.is_none() {
		return value.new_error('ValueError', 'max() iterable argument is empty')
	}
	return media
}

fn (mut x Weibo) status_by_id(status_id string) !Value {
	url := '${x.root}/ajax/statuses/show?id=${status_id}&isGetLongText=true'
	return x.request_json(url)!
}

fn (mut x Weibo) user_info(user string) !Value {
	key := if x.prefix == 'n' { 'screen_name' } else { 'custom' }
	url := '${x.root}/ajax/profile/info?${key}=${user}'
	return x.request_json(url, interval: false)!.at('data', 'user')!
}

fn (mut x Weibo) user_id() !Value {
	user := x.user
	if re.re(r'\d{10,}').fullmatch(user) != none {
		return v(value.slice(user, -10))
	}
	return x.user_info(user)!.at('idstr')!
}

// Pages is the generator that upstream's _pagination() returns: it can fetch its first page, and send
// what is on it later.
struct Pages {
	url       string
	params    Value
	headers   Value
	since_key string
mut:
	x       &Weibo
	fetched bool  // `data` has a page that has not been sent
	data    Value // None after the last page
}

fn (mut x Weibo) pages(endpoint string, params Value, since_key string) !Pages {
	return Pages{
		x:         x
		url:       '${x.root}/ajax${endpoint}'
		params:    params
		headers:   dict({
			'Accept':           v('application/json, text/plain, */*')
			'X-Requested-With': v('XMLHttpRequest')
			'X-XSRF-TOKEN':     value.none_
			'Referer':          v('${x.root}/u/${params.at('uid')!}')
		})
		since_key: since_key
	}
}

fn (mut x Weibo) pagination(endpoint string, params Value, emit Emit) ! {
	mut pages := x.pages(endpoint, params, 'sinceid')!
	pages.statuses(emit)!
}

// fetch gets the data of the next page.
fn (mut p Pages) fetch() ! {
	p.fetched = true
	p.data = value.none_
	for {
		response := p.x.request(p.url, params: p.params, headers: p.headers)!
		p.headers.set('X-XSRF-TOKEN', if token := response.cookies.get('XSRF-TOKEN') {
			v(token)
		} else {
			value.none_
		})

		page := response.json()!
		ok := page.get_or('ok', 0)
		if !ok.truthy() {
			p.x.log.debug(value.bytes(response.content()!).str())
			if !p.params.has('since_id') { // first iteration
				return exception.abort('"${page.get('msg').or_(v('unknown error'))}"')
			}
		} else if ok.compare(v(0))! < 0 {
			p.x.request(p.x.root + '/')!.content()!
			continue
		}

		data := page.at('data') or { return key_error(err) }
		data.at('list') or { return key_error(err) }
		p.data = data
		return
	}
}

// key_error passes on every error except a KeyError.
fn key_error(err IError) ! {
	if value.error_name(err) != 'KeyError' {
		return err
	}
}

// album_list fetches the first page, and returns the subalbums that it lists.
fn (mut p Pages) album_list() !Value {
	p.fetch()!
	return p.data.get('album_list').or_(new_list())
}

// statuses emits the statuses of all pages.
fn (mut p Pages) statuses(emit Emit) ! {
	for {
		if !p.fetched {
			p.fetch()!
		}
		if p.data.is_none() {
			return
		}
		for status in p.data.at('list')!.iter()! {
			emit(status)!
		}
		if !p.advance()! {
			p.data = value.none_
			return
		}
		p.fetched = false
	}
}

// advance sets the parameters for the page after `data`, if there is one.
fn (mut p Pages) advance() !bool {
	data, params := p.data, p.params

	// videos, newvideo
	cursor := data.get('next_cursor')
	if cursor.truthy() {
		if cursor == v(-1) {
			return false
		}
		params.set('cursor', cursor)
		return true
	}

	// album
	if data.has('since_id') {
		since_id := data.at('since_id')!
		params.set(p.since_key, since_id)
		if !since_id.truthy() {
			return false
		}
		if params.has('page') {
			params.set('page', params.at('page')!.int() + 1)
		}
		return true
	}

	statuses := data.at('list')!

	// home, article
	if params.has('page') {
		if !statuses.truthy() {
			return false
		}
		params.set('page', params.at('page')!.int() + 1)
		return true
	}

	// feed, last album page
	last := statuses.idx(-1) or { return false }
	id := last.at('id') or {
		key_error(err)!
		return false
	}
	if !id.is_int() {
		return value.new_error('TypeError',
			"unsupported operand type(s) for -: '${id.type_name()}' and 'int'")
	}
	params.set('since_id', id.int() - 1)
	return true
}

fn (mut x Weibo) sina_visitor_system(response_ &http.Response) ! {
	x.log.info('Sina Visitor System')

	page := x.base_request('https://passport.weibo.com/visitor/genvisitor2',
		method:  'POST'
		headers: {
			'Referer': response_.url
		}
		data:    dict({
			'cb':         v('visitor_gray_callback')
			'ver':        v('20250916')
			'tid':        v('')
			'from':       v('weibo')
			'webdriver':  v('false')
			'return_url': v('https://weibo.com/')
		})
	)!.text()
	data := util.json_loads(text.extr(page, '(', ');'))!.at('data')!

	response := x.base_request('https://passport.weibo.com/visitor/visitor',
		params:          dict({
			'a':     v('crossdomain')
			't':     data.get('tid')
			'sp':    data.at('subp')!
			's':     data.at('sub')!
			'from':  v('weibo')
			'_rand': v(random.random())
			'url':   v(response_.url)
		})
		allow_redirects: false
	)!
	x.cache_update('weibo._cookie_cache', extractor.cookie_jar(response.cookies), exp: 365 * 86400)
}

// WeiboUser are weibo user profiles.
struct WeiboUser {
	Weibo
}

// The class table has no `dispatch: true` here: _init() is needed for user_id().
fn (mut x WeiboUser) items() ! {
	base := '${x.root}/u/${x.user_id()!}?tabtype='
	x.dispatch_extractors([
		['WeiboHomeExtractor', base + 'home'],
		['WeiboFeedExtractor', base + 'feed'],
		['WeiboVideosExtractor', base + 'video'],
		['WeiboNewvideoExtractor', base + 'newVideo'],
		['WeiboArticleExtractor', base + 'article'],
		['WeiboAlbumExtractor', base + 'album'],
	],
		default: ['feed']
		alt:     [
			['album', 'subalbums', base + 'album-only'],
		]
	)!
}

// WeiboHome are weibo 'home' listings.
struct WeiboHome {
	Weibo
}

fn (mut x WeiboHome) items() ! {
	x.status_items(fn [mut x] (emit Emit) ! {
		endpoint := '/profile/myhot'
		params := dict({
			'uid':     x.user_id()!
			'page':    v(1)
			'feature': v('2')
		})
		x.pagination(endpoint, params, emit)!
	})!
}

// WeiboFeed are weibo user feeds.
struct WeiboFeed {
	Weibo
}

fn (mut x WeiboFeed) items() ! {
	x.status_items(fn [mut x] (emit Emit) ! {
		endpoint := '/statuses/mymblog'
		params := dict({
			'uid':     x.user_id()!
			'feature': v('0')
		})
		if x.logged_in {
			params.set('page', 1)
		}
		x.pagination(endpoint, params, emit)!
	})!
}

// WeiboVideos are weibo 'video' listings.
struct WeiboVideos {
	Weibo
}

fn (mut x WeiboVideos) items() ! {
	x.status_items(fn [mut x] (emit Emit) ! {
		endpoint := '/profile/getprofilevideolist'
		params := dict({
			'uid': x.user_id()!
		})

		x.pagination(endpoint, params, fn [emit] (status Value) ! {
			emit(status.at('video_detail_vo')!)!
		})!
	})!
}

// WeiboNewvideo are weibo 'newVideo' listings.
struct WeiboNewvideo {
	Weibo
}

fn (mut x WeiboNewvideo) items() ! {
	x.status_items(fn [mut x] (emit Emit) ! {
		endpoint := '/profile/getWaterFallContent'
		params := dict({
			'uid': x.user_id()!
		})
		x.pagination(endpoint, params, emit)!
	})!
}

// WeiboArticle are weibo 'article' listings.
struct WeiboArticle {
	Weibo
}

fn (mut x WeiboArticle) items() ! {
	x.status_items(fn [mut x] (emit Emit) ! {
		endpoint := '/statuses/mymblog'
		params := dict({
			'uid':     x.user_id()!
			'page':    v(1)
			'feature': v('10')
		})
		x.pagination(endpoint, params, emit)!
	})!
}

// WeiboAlbum are weibo 'album' listings.
struct WeiboAlbum {
	Weibo
}

fn (mut x WeiboAlbum) items() ! {
	subalbum := x.group(2)

	if subalbum == '' && !x.config('subalbums', v(false)).truthy() {
		x.status_items(fn [mut x] (emit Emit) ! {
			x.statuses(emit)!
		})!
		return
	}

	x.directory_fmt = ['{category}', '{user[screen_name]}', 'Album', "{subalbum[pic_title]|''}"]
	x.filename_fmt = '{filename}.{extension}'
	x.archive_fmt = '{subalbum[pic_title]}_{pid}'
	x.items_subalbum(subalbum)!
}

fn (mut x WeiboAlbum) items_subalbum(subalbum string) ! {
	user := x.user_info(x.user)!
	x.kwdict.set('user', user)
	base := x.root + '/ajax/common/download?pid='

	mut albums := x.albums(user.at('idstr')!, subalbum)!
	for mut album in albums {
		x.kwdict.set('subalbum', album.data)
		x.yield_directory(new_dict())!
		album.pages.statuses(fn [mut x, base] (file Value) ! {
			if in_(file, 'pid')! {
				pid := file.at('pid')!
				file.set('filename', pid)
				file.set('extension', 'jpg')
				x.yield_url(base + pid.to_str()!, file)!
			} else if file.has('mid') {
				mid := file.at('mid')!
				status := x.status_by_id(mid.str())!
				if status.get('ok') != v(1) {
					x.log.debug('Skipping status ${mid} (${status})')
				} else {
					x.status_items(fn [status] (emit Emit) ! {
						emit(status)!
					})!
					x.yield_directory(new_dict())!
				}
			}
		})!
	}
}

fn (mut x WeiboAlbum) statuses(emit Emit) ! {
	endpoint := '/profile/getImageWall'
	params := dict({
		'uid': x.user_id()!
	})

	seen := value.new_set([])!
	x.pagination(endpoint, params, fn [mut x, emit, seen] (image Value) ! {
		mid := image.at('mid')!
		if !seen.contains(mid) {
			seen.add(mid)!
			status := x.status_by_id(mid.str())!
			if status.get('ok') != v(1) {
				x.log.debug('Skipping status ${mid} (${status})')
			} else {
				emit(status)!
			}
		}
	})!
}

// Album is a subalbum, or the whole album, and the generator of its files.
struct Album {
	data Value
mut:
	pages Pages
}

fn (mut x WeiboAlbum) albums(uid Value, subalbum_ string) ![]Album {
	endpoint := '/profile/getImageWall'
	params := dict({
		'uid':       uid
		'sinceid':   v('0')
		'has_album': v('true')
	})
	mut album := x.pages(endpoint, params, 'sinceid')!
	subalbums := album.album_list()!

	if subalbum_ == '' || subalbum_ == '0' {
		return [Album{new_dict(), album}]
	}

	if subalbum_ == 'all' || subalbum_ == 'only' {
		mut results := []Album{}
		for sub in subalbums.iter()! {
			results << x.subalbum(uid, sub)!
		}
		if subalbum_ == 'all' {
			results << Album{new_dict(), album}
		}
		return results
	}

	if re.re(r'\d+').fullmatch(subalbum_) != none {
		num := text.parse_int(subalbum_)
		if num > subalbums.len() {
			return exception.not_found('subalbum')
		}
		sub := subalbums.idx(int(num) - 1) or { return exception.not_found('subalbum') }
		return [x.subalbum(uid, sub)!]
	}

	title := v(text.unquote(subalbum_))
	for sub in subalbums.iter()! {
		if sub.at('pic_title')! == title {
			return [x.subalbum(uid, sub)!]
		}
	}
	return exception.not_found('subalbum')
}

// subalbum is an entry of albums(), with upstream's _pagination_subalbum().
fn (mut x WeiboAlbum) subalbum(uid Value, sub Value) !Album {
	params := dict({
		'uid':         uid
		'containerid': v(text.unquote(sub.at('containerid')!.str()))
	})
	return Album{sub, x.pages('/profile/getAlbumDetail', params, 'since_id')!}
}

// WeiboStatus is a weibo status.
struct WeiboStatus {
	Weibo
}

fn (mut x WeiboStatus) items() ! {
	x.status_items(fn [mut x] (emit Emit) ! {
		status := x.status_by_id(x.user)!
		if status.get('ok') != v(1) {
			x.log.debug(status.str())
			return exception.not_found('status')
		}
		emit(status)!
	})!
}
