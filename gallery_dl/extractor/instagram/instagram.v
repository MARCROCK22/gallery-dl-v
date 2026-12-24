// Copyright 2018-2020 Leonardo Taccari
// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.instagram.com/
module instagram

import math.big
import gallery_dl.aes
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?instagram\.com'

// site is what the classes have in common.
const site = Class{
	browser:          'chrome'
	category:         'instagram'
	directory_fmt:    ['{category}', '{username}']
	filename_fmt:     '{sidecar_media_id:?/_/}{media_id}.{extension}'
	archive_fmt:      '{media_id}'
	root:             'https://www.instagram.com'
	cookies_domain:   '.instagram.com'
	useragent:        util.useragent_chrome
	request_interval: '6.0-12.0'
}

pub const classes = [
	Class{
		...site
		name:        'InstagramShareExtractor'
		subcategory: 'share'
		pattern:     base_pattern + '/share/(?:(?:p|tv|reels?())/)?[^/?#]+'
		example:     'https://www.instagram.com/share/abcdefg/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/(?:[^/?#]+/)?(?:p|tv|reels?())/([^/?#]+)'
		example:     'https://www.instagram.com/p/abcdefg/'
		new:         fn () Site {
			return &InstagramPost{}
		}
	},
	Class{
		...site
		name:           'InstagramUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/?(?:\$|[?#])'
		example:        'https://www.instagram.com/USER/'
		new:            fn () Site {
			return &InstagramUser{}
		}
	},
	Class{
		...site
		name:        'InstagramPostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/posts'
		example:     'https://www.instagram.com/USER/posts/'
		new:         fn () Site {
			return &InstagramPosts{}
		}
	},
	Class{
		...site
		name:        'InstagramPhotosExtractor'
		subcategory: 'photos'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/photos'
		example:     'https://www.instagram.com/USER/photos/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramReelsExtractor'
		subcategory: 'reels'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/reels'
		example:     'https://www.instagram.com/USER/reels/'
		new:         fn () Site {
			return &InstagramReels{}
		}
	},
	Class{
		...site
		name:        'InstagramTaggedExtractor'
		subcategory: 'tagged'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/tagged'
		example:     'https://www.instagram.com/USER/tagged/'
		new:         fn () Site {
			return &InstagramTagged{}
		}
	},
	Class{
		...site
		name:        'InstagramRepostsExtractor'
		subcategory: 'reposts'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/reposts'
		example:     'https://www.instagram.com/USER/reposts/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramSavedExtractor'
		subcategory: 'saved'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/saved(?:/all-posts)?/?\$'
		example:     'https://www.instagram.com/USER/saved/'
		new:         fn () Site {
			return &InstagramSaved{}
		}
	},
	Class{
		...site
		name:        'InstagramCollectionExtractor'
		subcategory: 'collection'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/saved/([^/?#]+)/([^/?#]+)'
		example:     'https://www.instagram.com/USER/saved/COLLECTION/12345'
		new:         fn () Site {
			return &InstagramCollection{}
		}
	},
	Class{
		...site
		name:        'InstagramStoriesTrayExtractor'
		subcategory: 'stories-tray'
		pattern:     base_pattern + '/stories/me/?\$()'
		example:     'https://www.instagram.com/stories/me/'
		new:         fn () Site {
			return &InstagramStoriesTray{}
		}
	},
	Class{
		...site
		name:        'InstagramStoriesExtractor'
		subcategory: 'stories'
		pattern:     base_pattern + r'/s(?:tories/(?:highlights/(\d+)|([^/?#]+)(?:/(\d+))?)|/(aGlnaGxpZ2h0[^/?#]+)(?:\?story_media_id=(\d+))?)'
		example:     'https://www.instagram.com/stories/USER/'
		new:         fn () Site {
			return &InstagramStories{}
		}
	},
	Class{
		...site
		name:        'InstagramHighlightsCoversExtractor'
		subcategory: 'highlights-covers'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/(?:highlights/)?covers'
		example:     'https://www.instagram.com/USER/highlights/covers/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'InstagramHighlightsExtractor'
		subcategory: 'highlights'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/highlights'
		example:     'https://www.instagram.com/USER/highlights/'
		new:         fn () Site {
			return &InstagramHighlights{}
		}
	},
	Class{
		...site
		name:        'InstagramFollowersExtractor'
		subcategory: 'followers'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/followers'
		example:     'https://www.instagram.com/USER/followers/'
		new:         fn () Site {
			return &InstagramFollowers{}
		}
	},
	Class{
		...site
		name:        'InstagramFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/following'
		example:     'https://www.instagram.com/USER/following/'
		new:         fn () Site {
			return &InstagramFollowing{}
		}
	},
	Class{
		...site
		name:          'InstagramTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{subcategory}', '{tag}']
		pattern:       base_pattern + '/explore/tags/([^/?#]+)'
		example:       'https://www.instagram.com/explore/tags/TAG/'
		new:           fn () Site {
			return &InstagramTag{}
		}
	},
	Class{
		...site
		name:        'InstagramInfoExtractor'
		subcategory: 'info'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/info'
		example:     'https://www.instagram.com/USER/info/'
		new:         fn () Site {
			return &InstagramInfo{}
		}
	},
	Class{
		...site
		name:        'InstagramAvatarExtractor'
		subcategory: 'avatar'
		pattern:     base_pattern + '/(?!(?:p|tv|reel|explore|stories)/)([^/?#]+)/avatar'
		example:     'https://www.instagram.com/USER/avatar/'
		new:         fn () Site {
			return &InstagramAvatar{}
		}
	},
]

const api_root = 'https://www.instagram.com/api'

const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'

const tag_pattern = re.re(r'#\w+')

const chrome_pattern = re.re(r'Chrome/\d{3,}\.\d+\.\d+\.\d+(?!\d* Mobile)')

// Posts is what upstream has generators for: nothing happens before it is called.
type Posts = fn (emit value.Emit) !

// list_posts are the posts of a list.
fn list_posts(posts Value) Posts {
	return fn [posts] (emit Emit) ! {
		for post in posts.iter()! {
			emit(post)!
		}
	}
}

// islice is itertools.islice(posts, stop).
fn islice(posts Posts, stop Value) !Posts {
	if stop.kind !in [.boolean, .integer] || stop.int() < 0 {
		return value.new_error('ValueError',
			'Stop argument for islice() must be None or an integer: 0 <= x <= sys.maxsize.')
	}
	return fn [posts, stop] (emit Emit) ! {
		mut left := stop.int()
		if left == 0 {
			return
		}
		posts(fn [emit, mut left] (post Value) ! {
			emit(post)!
			left--
			if left == 0 {
				return value.stop_iteration()
			}
		}) or { value.stopped(err)! }
	}
}

// Instagram is the base of the instagram extractors.
struct Instagram {
	extractor.Extractor
mut:
	api           Api    = &InstagramRestAPI{}
	www_claim     string = '0'
	csrf_token    string
	logged_in     bool = true
	cursor        Value
	cursor_update bool = true // false when the option 'cursor' turns _update_cursor() off
	user          Value
	static_video  bool
	warn_video    bool
	warn_image    int
	videos_dash   bool
}

// InstagramSite is a site whose items() is items().
interface InstagramSite {
	Site
mut:
	instagram() &Instagram
	metadata() !Value
	posts() !Posts
	extract_pinned(post Value) Value
}

fn (mut x Instagram) instagram() &Instagram {
	return unsafe { &x }
}

fn (mut x Instagram) init() ! {
	x.csrf_token = util.generate_token()
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		return x.checked_request(url, a)!
	}

	x.cookies.set('csrftoken', x.csrf_token, x.cookies_domain)

	if x.config('api') == v('graphql') {
		x.api = new_graphql_api(mut x)
	} else {
		x.api = new_rest_api(mut x)
	}

	x.static_video = x.config('static-videos', v(true)).truthy()
	x.warn_video = x.config('warn-videos', v(true)).truthy()
	warn_image := x.config('warn-images', v(true))
	x.warn_image = if !warn_image.truthy() {
		9
	} else if warn_image == v('all') || warn_image == v('both') {
		1
	} else {
		0
	}
}

// items is InstagramExtractor.items().
fn items(mut s InstagramSite) ! {
	mut x := s.instagram()
	x.login()!

	data := s.metadata()!

	videos := x.config('videos', v(true))
	x.videos_dash = videos.truthy() && videos != v('merged')

	mut previews := x.config('previews', v(false))
	if previews.is_str() {
		previews = v(previews.s.split(','))
	} else if previews.truthy() && !previews.is_list() {
		previews = v(['video', 'audio'])
	}
	previews_video := previews.contains('video')
	previews_audio := previews.contains('audio')

	audio := x.config('audio', v(false)).truthy()
	max_posts := x.config('max-posts')
	order := x.config('order-files')
	reverse := order.truthy() && order.idx(0)! in [v('r'), v('d')]
	videos_headers := v({
		'User-Agent': 'Mozilla/5.0'
	})

	mut posts := s.posts()!
	if max_posts.truthy() {
		posts = islice(posts, max_posts)!
	}

	posts(fn [mut s, mut x, data, videos, previews_video, previews_audio, audio, reverse, videos_headers] (item Value) ! {
		post := if item.has('__typename') {
			x.parse_post_graphql(item)!
		} else {
			x.parse_post_rest(item, s.extract_pinned(item))!
		}

		if x.user.truthy() {
			post.set('user', x.user)
		}
		post.update(data)
		files := post.pop('_files')

		post.set('count', files.len())
		x.yield_directory(post)!

		if reverse {
			files.reverse()
		}

		for entry in files.arr() {
			file := post.merge(entry)

			mut url := file.get('audio_url')
			if url.truthy() {
				if audio {
					file.set('_http_headers', videos_headers)
					text.nameext_from_url(url.str(), file)
					x.yield_url(url.str(), file)!
				}
				if !previews_audio {
					continue
				}
				file.set('media_id', file.at('media_id')!.to_str()! + 'p')
			} else {
				url = file.get('video_url')
				if url.truthy() {
					if videos.truthy() {
						file.set('_http_headers', videos_headers)
						text.nameext_from_url(url.str(), file)
						if x.videos_dash && file.has('_ytdl_manifest_data') {
							file.set('_fallback', v([url]))
							file.set('_ytdl_manifest', 'dash')
							url = v('ytdl:${post.at('post_url')!}${file.at('num')!}.mp4')
						}
						x.yield_url(url.str(), file)!
					}
					if !previews_video {
						continue
					}
					file.set('media_id', file.at('media_id')!.to_str()! + 'p')
				}
			}

			display_url := file.at('display_url')!.or_(v('')).str()
			text.nameext_from_url(display_url, file)
			if file.at('extension')! == v('webp') && display_url.contains('stp=dst-jpg') {
				file.set('extension', 'jpg')
			}
			x.yield_url(display_url, file)!
		}
	})!
}

fn (mut x Instagram) metadata() !Value {
	return new_dict()
}

fn (mut x Instagram) posts() !Posts {
	return list_posts(new_list())
}

fn (mut x Instagram) finalize(status int) ! {
	if status != 0 && x.cursor.truthy() {
		x.log.info("Use '-o cursor=${x.cursor}' to continue downloading from the current position")
	}
}

// checked_request is request() of upstream's class.
fn (mut x Instagram) checked_request(url string, a RequestArgs) !&http.Response {
	response := x.base_request(url, a)!

	if response.history.len > 0 {
		page := if response.url.contains('/accounts/login/') {
			'login'
		} else if response.url.contains('/challenge/') {
			'challenge'
		} else if response.url.len > 24 && response.url.len < 28 && response.url.ends_with('/') {
			'home'
		} else {
			''
		}

		if page != '' {
			return exception.abort('HTTP redirect to ${page} page (${response.url.all_before('?')})')
		}
	}

	if www_claim := response.headers.get('x-ig-set-www-claim') {
		x.www_claim = www_claim
	}

	if csrf_token := response.cookies.get('csrftoken') {
		x.csrf_token = csrf_token
	}

	return response
}

fn (mut x Instagram) login() ! {
	if x.cookies_check(['sessionid']) {
		return
	}

	username, _ := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('instagram._login_impl-${username}', fn [mut x] () !Value {
			return x.login_impl()
		},
			exp: 90 * 86400
			mem: false
		)!)
		return
	}

	x.logged_in = false
}

fn (mut x Instagram) login_impl() Value {
	x.log.error('Login with username & password is no longer supported. Use browser cookies instead.')
	return new_dict()
}

// parse_post_rest makes the metadata of a post. `pinned` is what extract_pinned() finds in it.
fn (mut x Instagram) parse_post_rest(post Value, pinned Value) !Value {
	mut data := new_dict()
	mut items := new_list()
	if post.has('items') { // story or highlight
		items = post.at('items')!
		reel_id := post.at('id')!.str().all_after_last(':')
		expires := post.get('expiring_at')
		post_url := if expires.truthy() {
			'${x.root}/stories/${post.at('user', 'username')!}/'
		} else {
			'${x.root}/stories/highlights/${reel_id}/'
		}
		data = dict({
			'user':           post.get('user')
			'expires':        v(dt.parse_ts(expires))
			'post_id':        v(reel_id)
			'post_shortcode': v(shortcode_from_id(v(reel_id))!)
			'post_url':       v(post_url)
			'type':           v(if expires.truthy() { 'story' } else { 'highlight' })
		})
		if post.has('title') {
			data.set('highlight_title', post.at('title')!)
		}
		if expires.truthy() && !post.get('seen').truthy() {
			if !expires.is_number() {
				return value.new_error('TypeError', "unsupported operand type(s) for -: '${expires.type_name()}' and 'int'")
			}
			post.set('seen', if expires.is_float() {
				v(expires.f64() - 86400)
			} else {
				v(expires.int() - 86400)
			})
		}
	} else { // regular image/video post
		data = dict({
			'post_id':        post.at('pk')!
			'post_shortcode': post.at('code')!
			'likes':          post.get_or('like_count', 0)
			'liked':          post.get_or('has_liked', false)
			'pinned':         pinned
		})

		caption := post.at('caption')!
		data.set('description', if caption.truthy() { caption.at('text')! } else { v('') })

		set_tags(data)!

		location := post.get('location')
		if location.truthy() {
			slug := text.lower(location.at('short_name')!.as_str('replace')!.replace(' ', '-'))
			data.set('location_id', location.at('pk')!)
			data.set('location_slug', slug)
			data.set('location_url', '${x.root}/explore/locations/${location.at('pk')!}/${slug}/')
		}

		coauthors := post.get('coauthor_producers')
		if coauthors.truthy() {
			mut users := []Value{}
			for user in coauthors.iter()! {
				users << tagged_user(user.at('pk')!, user)!
			}
			data.set('coauthors', users)
		}

		items = post.get('carousel_media')
		if items.truthy() {
			data.set('sidecar_media_id', data.at('post_id')!)
			data.set('sidecar_shortcode', data.at('post_shortcode')!)
		} else {
			items = v([post])
		}
	}

	owner := post.at('user')!
	data.set('owner_id', owner.at('pk')!)
	data.set('username', owner.get('username'))
	data.set('fullname', owner.get('full_name'))
	date := v(dt.parse_ts(post.get('taken_at').or_(post.get('created_at')).or_(post.get('seen'))))
	data.set('date', date)
	data.set('post_date', date)
	files := new_list()
	data.set('_files', files)
	mut num := 0
	for item in items.iter()! {
		num++

		image := first_candidate(item) or {
			x.log.warning('Missing media in post ${data.at('post_shortcode')!}')
			continue
		}

		if !x.static_video {
			type_orig := item.get('original_media_type')
			if type_orig == v(1) && type_orig != item.get('media_type')
				&& item.pop('video_versions').truthy() {
				item.set('original_width', image.at('width')!)
				item.set('original_height', image.at('height')!)
			}
		}

		width_orig := item.get_or('original_width', 0)
		height_orig := item.get_or('original_height', 0)

		mut video := value.none_
		mut manifest := value.none_
		mut width := value.none_
		mut height := value.none_
		video_versions := item.get('video_versions')
		if video_versions.truthy() {
			video = best_version(video_versions)!

			manifest = item.get('video_dash_manifest')
			if manifest.truthy() && x.videos_dash {
				width = width_orig
				height = height_orig
			} else {
				width = video.at('width')!
				height = video.at('height')!
			}

			if x.warn_video {
				x.warn_video = false
				useragent := x.session.headers.get('User-Agent') or {
					return value.new_error('TypeError', 'expected string or bytes-like object')
				}
				if chrome_pattern.search(useragent) == none {
					x.log.warning('Potentially lowered video quality due to non-Chrome User-Agent')
				}
			}
		} else {
			width = image.at('width')!
			height = image.at('height')!

			if x.warn_image < int(is_smaller(width, width_orig)!) +
				int(is_smaller(height, height_orig)!) {
				x.log.warning('${data.at('post_shortcode')!}: Available image resolutions lower than the original (${width}x${height} < ${width_orig}x${height_orig}). Consider refreshing your cookies.')
			}
		}

		source := if video_versions.truthy() { video } else { image }
		shortcode := item.get('code')
		media := dict({
			'num':             v(num)
			'date':            v(dt.parse_ts(item.get('taken_at').or_(source.get('taken_at')).or_(post.get('taken_at'))))
			'media_id':        item.at('pk')!
			'shortcode':       if shortcode.truthy() {
				shortcode
			} else {
				v(shortcode_from_id(item.at('pk')!)!)
			}
			'display_url':     image.at('url')!
			'video_url':       if video.truthy() { video.at('url')! } else { value.none_ }
			'width':           width
			'width_original':  width_orig
			'height':          height
			'height_original': height_orig
		})

		if !manifest.is_none() {
			media.set('_ytdl_manifest_data', manifest)
		}
		if item.has('owner') {
			media.set('owner', item.at('owner')!)
		}
		if item.has('reshared_story_media_author') {
			media.set('author', item.at('reshared_story_media_author')!)
		}
		if item.has('expiring_at') {
			media.set('expires', dt.parse_ts(item.at('expiring_at')!))
		}
		if item.has('subscription_media_visibility') {
			media.set('subscription', item.at('subscription_media_visibility')!)
		}
		if item.has('audience') {
			media.set('audience', item.at('audience')!)
		}

		extract_tagged_users(item, media)!
		files.push(media)

		stickers := item.get('story_music_stickers')
		if stickers.truthy() {
			if info := stickers.idx(0) {
				add_audio(files, num, item, media, info) or { x.log.traceback(err) }
			} else {
				x.log.traceback(err)
			}
		}
	}

	metadata := post.get('music_metadata')
	if metadata.truthy() {
		add_audio(files, num, post, data, metadata.get('music_info')) or { x.log.traceback(err) }
	}

	if post.has('subscription_media_visibility') {
		data.set('subscription', post.at('subscription_media_visibility')!)
	}
	if !data.has('type') {
		if files.len() == 1 && files.idx(0)!.at('video_url')!.truthy() {
			data.set('type', 'reel')
			data.set('post_url', '${x.root}/reel/${post.at('code')!}/')
		} else {
			data.set('type', 'post')
			data.set('post_url', '${x.root}/p/${post.at('code')!}/')
		}
	}

	return data
}

fn (mut x Instagram) parse_post_graphql(item Value) !Value {
	typename := item.at('__typename')!

	mut post := item
	if x.logged_in {
		if post.get('is_video').truthy() && !post.has('video_url') {
			post = x.api.media_item(post.at('id')!)!
		} else if typename == v('GraphSidecar') && !post.has('edge_sidecar_to_children') {
			post = x.api.media_item(post.at('id')!)!
		}
	}

	pinned := post.get_or('pinned_for_users', value.tuple([]))
	if pinned.truthy() {
		for index, user in pinned.iter()! {
			pinned.set_idx(index, user.at('id')!.to_int()!)!
		}
	}

	owner := post.at('owner')!
	mut captions := []string{}
	for edge in post.at('edge_media_to_caption', 'edges')!.iter()! {
		captions << edge.at('node', 'text')!.to_str()!
	}
	date := v(dt.parse_ts(post.at('taken_at_timestamp')!))
	data := dict({
		'typename':       typename
		'likes':          post.at('edge_media_preview_like', 'count')!
		'liked':          post.get_or('viewer_has_liked', false)
		'pinned':         pinned
		'owner_id':       owner.at('id')!
		'username':       owner.get('username')
		'fullname':       owner.get('full_name')
		'post_id':        post.at('id')!
		'post_shortcode': post.at('shortcode')!
		'post_url':       v('${x.root}/p/${post.at('shortcode')!}/')
		'post_date':      date
		'description':    v(text.parse_unicode_escapes(captions.join('\n')))
		'date':           date
	})

	set_tags(data)!

	location := post.get('location')
	if location.truthy() {
		data.set('location_id', location.at('id')!)
		data.set('location_slug', location.at('slug')!)
		data.set('location_url', '${x.root}/explore/locations/${location.at('id')!}/${location.at('slug')!}/')
	}

	coauthors := post.get('coauthor_producers')
	if coauthors.truthy() {
		mut users := []Value{}
		for user in coauthors.iter()! {
			users << dict({
				'id':       user.at('id')!
				'username': user.at('username')!
			})
		}
		data.set('coauthors', users)
	}

	files := new_list()
	data.set('_files', files)
	if post.has('edge_sidecar_to_children') {
		for num, edge in post.at('edge_sidecar_to_children', 'edges')!.iter()! {
			node := edge.at('node')!
			dimensions := node.at('dimensions')!
			shortcode := node.get('shortcode')
			media := dict({
				'num':               v(num + 1)
				'media_id':          node.at('id')!
				'date':              date
				'shortcode':         if shortcode.truthy() {
					shortcode
				} else {
					v(shortcode_from_id(node.at('id')!)!)
				}
				'display_url':       node.at('display_url')!
				'video_url':         node.get('video_url')
				'width':             dimensions.at('width')!
				'height':            dimensions.at('height')!
				'sidecar_media_id':  post.at('id')!
				'sidecar_shortcode': post.at('shortcode')!
			})
			extract_tagged_users(node, media)!
			files.push(media)
		}
	} else {
		dimensions := post.at('dimensions')!
		media := dict({
			'media_id':    post.at('id')!
			'date':        date
			'shortcode':   post.at('shortcode')!
			'display_url': post.at('display_url')!
			'video_url':   post.get('video_url')
			'width':       dimensions.at('width')!
			'height':      dimensions.at('height')!
		})
		extract_tagged_users(post, media)!
		files.push(media)
	}

	return data
}

// set_tags sets the tags that are in the description.
fn set_tags(data Value) ! {
	description := data.at('description')!
	if !description.is_str() {
		return value.new_error('TypeError', 'expected string or bytes-like object')
	}
	mut tags := util.unique(tag_pattern.findall(description.s))
	if tags.len > 0 {
		tags.sort()
		data.set('tags', tags)
	}
}

fn first_candidate(item Value) !Value {
	return item.at('image_versions2', 'candidates')!.idx(0)!
}

// best_version is the version of a video with the largest size and type.
fn best_version(versions Value) !Value {
	mut best := value.none_
	mut best_key := value.none_
	for i, version in versions.iter()! {
		key := v([version.at('width')!, version.at('height')!, version.at('type')!])
		if i == 0 || key.compare(best_key)! > 0 {
			best = version
			best_key = key
		}
	}
	return best
}

// is_smaller tells whether a size is more than 10% below the original one.
fn is_smaller(size Value, original Value) !bool {
	if !size.is_number() || !original.is_number() {
		return value.new_error('TypeError', "'<' not supported between instances of '${size.type_name()}' and '${original.type_name()}'")
	}
	return size.f64() * 1.1 < original.f64()
}

fn extract_tagged_users(src Value, dest Value) ! {
	tagged_users := new_list()
	dest.set('tagged_users', tagged_users)

	edges := src.get('edge_media_to_tagged_user')
	if edges.truthy() {
		for edge in edges.at('edges')!.iter()! {
			user := edge.at('node', 'user')!
			tagged_users.push(tagged_user(user.at('id')!, user)!)
		}
	}

	usertags := src.get('usertags')
	if usertags.truthy() {
		for tag in usertags.at('in')!.iter()! {
			user := tag.at('user')!
			tagged_users.push(tagged_user(user.at('pk')!, user)!)
		}
	}

	mentions := src.get('reel_mentions')
	if mentions.truthy() {
		for mention in mentions.iter()! {
			user := mention.at('user')!
			tagged_users.push(tagged_user(user.get('pk'), user)!)
		}
	}

	stickers := src.get('story_bloks_stickers')
	if stickers.truthy() {
		for entry in stickers.iter()! {
			sticker := entry.at('bloks_sticker')!
			if sticker.at('bloks_sticker_type')! == v('mention') {
				user := sticker.at('sticker_data', 'ig_mention')!
				tagged_users.push(tagged_user(user.at('account_id')!, user)!)
			}
		}
	}
}

fn tagged_user(id Value, user Value) !Value {
	return dict({
		'id':        id
		'username':  user.at('username')!
		'full_name': user.at('full_name')!
	})
}

fn (mut x Instagram) extract_pinned(post Value) Value {
	return post.get('timeline_pinned_user_ids').or_(post.get('clips_tab_pinned_user_ids')).or_(value.tuple([]))
}

// pinned_of is `post[key]`, or () without one.
fn pinned_of(post Value, key string) Value {
	return post.get_or(key, value.tuple([]))
}

// add_audio adds the music of a post to its files, if there is any. `num` is 0 without any item.
fn add_audio(files Value, num int, src Value, dest Value, info Value) ! {
	audio := extract_audio(src, dest, info)!
	if audio.is_none() {
		return
	}
	if num == 0 {
		return value.new_error('UnboundLocalError', "local variable 'num' referenced before assignment")
	}
	audio.set('num', num)
	files.push(audio)
}

fn extract_audio(src Value, dest Value, info Value) !Value {
	audio := info.get('music_asset_info')
	if !audio.truthy() {
		return value.none_
	}
	cinfo := info.get('music_consumption_info').or_(audio)

	title := audio.get('title')
	dest.set('audio_title', title)
	milliseconds := audio.get_or('duration_in_ms', 0)
	if !milliseconds.is_number() {
		return value.new_error('TypeError', "unsupported operand type(s) for /: '${milliseconds.type_name()}' and 'int'")
	}
	duration := milliseconds.f64() / 1000
	dest.set('audio_duration', duration)
	timestamps := audio.get('highlight_start_times_in_ms')
	dest.set('audio_timestamps', timestamps)
	artist := audio.get('display_artist').or_(cinfo.get('display_artist'))
	dest.set('audio_artist', artist)
	user := audio.get('ig_artist').or_(cinfo.get('ig_artist'))
	dest.set('audio_user', user)

	url := audio.at('progressive_download_url')!
	if !url.truthy() {
		return value.none_
	}
	return dict({
		'date':             v(dt.parse_ts(src.get('taken_at')))
		'media_id':         audio.at('id')!
		'shortcode':        v(shortcode_from_id(audio.at('id')!)!)
		'display_url':      audio.at('cover_artwork_uri')!
		'audio_url':        url
		'width':            v(0)
		'width_original':   v(0)
		'height':           v(0)
		'height_original':  v(0)
		'audio_user':       user
		'audio_title':      title
		'audio_artist':     artist
		'audio_duration':   v(duration)
		'audio_timestamps': timestamps
	})
}

fn (mut x Instagram) init_cursor() Value {
	cursor := x.config('cursor', v(true))
	if cursor.is_bool() && cursor.truthy() {
		return value.none_
	} else if !cursor.truthy() {
		x.cursor_update = false
	}
	return cursor
}

fn (mut x Instagram) update_cursor(cursor Value) Value {
	if !x.cursor_update {
		return cursor
	}
	if cursor.truthy() {
		x.log.debug('Cursor: ${cursor}')
	}
	x.cursor = cursor
	return cursor
}

const counts = [
	['count_media', 'edge_owner_to_timeline_media'],
	['count_video', 'edge_felix_video_timeline'],
	['count_saved', 'edge_saved_media'],
	['count_mutual', 'edge_mutual_followed_by'],
	['count_follow', 'edge_follow'],
	['count_followed', 'edge_followed_by'],
	['count_collection', 'edge_media_collections'],
]

fn (mut x Instagram) assign_user(user Value) {
	x.user = user

	for count in counts {
		user.set(count[0], user.pop(count[1]).at('count') or { v(0) })
	}
}

struct InstagramPost {
	Instagram
}

fn (mut x InstagramPost) setup() ! {
	if x.has_group(0) {
		x.set_category(x.cls.category, 'reel')
	}
}

fn (mut x InstagramPost) items() ! {
	items(mut x)!
}

fn (mut x InstagramPost) posts() !Posts {
	mut shortcode := x.group(3)
	if x.has_group(0) {
		url := text.ensure_http_scheme(x.url)
		headers := {
			'Sec-Fetch-Dest': 'empty'
			'Sec-Fetch-Mode': 'navigate'
			'Sec-Fetch-Site': 'same-origin'
		}
		location := x.request_location(url, headers: headers)!
		shortcode = v(location.split('/')).idx(-2)!.str()
	}
	return x.api.media(shortcode)!
}

struct InstagramUser {
	Instagram
}

fn (mut x InstagramUser) items() ! {
	base := '${x.root}/${x.group(0)}/'
	stories := '${x.root}/stories/${x.group(0)}/'
	x.dispatch_extractors([
		['InstagramInfoExtractor', base + 'info/'],
		['InstagramAvatarExtractor', base + 'avatar/'],
		['InstagramStoriesExtractor', stories],
		['InstagramHighlightsExtractor', base + 'highlights/'],
		['InstagramPostsExtractor', base + 'posts/'],
		['InstagramReelsExtractor', base + 'reels/'],
		['InstagramTaggedExtractor', base + 'tagged/'],
	], default: ['posts'])!
}

struct InstagramPosts {
	Instagram
}

fn (mut x InstagramPosts) items() ! {
	items(mut x)!
}

fn (mut x InstagramPosts) posts() !Posts {
	uid := x.api.user_id(x.group(0), true)!
	return x.api.user_feed(uid)!
}

fn (mut x InstagramPosts) extract_pinned(post Value) Value {
	return pinned_of(post, 'timeline_pinned_user_ids')
}

struct InstagramReels {
	Instagram
}

fn (mut x InstagramReels) items() ! {
	items(mut x)!
}

fn (mut x InstagramReels) posts() !Posts {
	uid := x.api.user_id(x.group(0), true)!
	return x.api.user_clips(uid)!
}

fn (mut x InstagramReels) extract_pinned(post Value) Value {
	return pinned_of(post, 'clips_tab_pinned_user_ids')
}

struct InstagramTagged {
	Instagram
mut:
	user_id Value
}

fn (mut x InstagramTagged) items() ! {
	items(mut x)!
}

fn (mut x InstagramTagged) metadata() !Value {
	mut user := value.none_
	if x.group(0).starts_with('id:') {
		x.user_id = v(x.group(0)[3..])
		if !x.config('metadata').truthy() {
			return dict({
				'tagged_owner_id': x.user_id
			})
		}
		user = x.api.user_by_id(x.user_id.str())!
	} else {
		x.user_id = x.api.user_id(x.group(0), true)!
		user = x.api.user_by_screen_name(x.group(0))!
	}

	return dict({
		'tagged_owner_id':  user.at('id')!
		'tagged_username':  user.at('username')!
		'tagged_full_name': user.at('full_name')!
	})
}

fn (mut x InstagramTagged) posts() !Posts {
	return x.api.user_tagged(x.user_id)!
}

struct InstagramGuide {
	Instagram
}

fn (mut x InstagramGuide) items() ! {
	items(mut x)!
}

fn (mut x InstagramGuide) metadata() !Value {
	return dict({
		'guide': x.api.guide(x.group(1))!
	})
}

fn (mut x InstagramGuide) posts() !Posts {
	return x.api.guide_media(x.group(1))!
}

struct InstagramSaved {
	Instagram
}

fn (mut x InstagramSaved) items() ! {
	items(mut x)!
}

fn (mut x InstagramSaved) posts() !Posts {
	return x.api.user_saved()!
}

struct InstagramCollection {
	Instagram
}

fn (mut x InstagramCollection) items() ! {
	items(mut x)!
}

fn (mut x InstagramCollection) metadata() !Value {
	return dict({
		'collection_id':   v(x.group(2))
		'collection_name': v(text.unescape(x.group(1)))
	})
}

fn (mut x InstagramCollection) posts() !Posts {
	return x.api.user_collection(x.group(2))!
}

struct InstagramStoriesTray {
	Instagram
}

fn (mut x InstagramStoriesTray) items() ! {
	base := x.root + '/stories/id:'
	for story in x.api.reels_tray()!.iter()! {
		story.set('date', dt.parse_ts(story.at('latest_reel_media')!))
		story.set('_extractor', 'InstagramStoriesExtractor')
		x.yield_queue('${base}${story.at('id')!}/', story)!
	}
}

struct InstagramStories {
	Instagram
mut:
	highlight_id string // '' for the stories of a user
	media_id     string
}

fn (mut x InstagramStories) setup() ! {
	if !x.has_group(1) {
		x.set_category(x.cls.category, 'highlights')
		x.highlight_id = if x.has_group(0) {
			'highlight:' + x.group(0)
		} else {
			data := aes.a2b_base64(x.group(3)) or { return value.new_error('Error', err.msg()) }
			text.decode_utf8(data)!
		}
	}

	x.media_id = if x.has_group(2) { x.group(2) } else { x.group(4) }
}

fn (mut x InstagramStories) items() ! {
	items(mut x)!
}

fn (mut x InstagramStories) posts() !Posts {
	reel_id := if x.highlight_id != '' {
		v(x.highlight_id)
	} else {
		x.api.user_id(x.group(1), true)!
	}
	reels := x.api.reels_media(reel_id)!

	if !reels.truthy() {
		return list_posts(new_list())
	}

	if x.media_id != '' {
		reel := reels.idx(0)!
		mut found := false
		for item in reel.at('items')!.iter()! {
			if item.at('pk')! == v(x.media_id) {
				reel.set('items', v([item]))
				found = true
				break
			}
		}
		if !found {
			return exception.not_found('story')
		}
	} else if x.config('split').truthy() {
		reel := reels.idx(0)!
		stories := new_list()
		for item in reel.at('items')!.iter()! {
			item.delete('user')
			copy_ := reel.copy()
			copy_.update(item)
			copy_.set('items', v([item]))
			stories.push(copy_)
		}
		return list_posts(stories)
	}

	return list_posts(reels)
}

struct InstagramHighlights {
	Instagram
}

fn (mut x InstagramHighlights) items() ! {
	items(mut x)!
}

fn (mut x InstagramHighlights) posts() !Posts {
	uid := x.api.user_id(x.group(0), true)!
	return x.api.highlights_media(uid)!
}

struct InstagramFollowers {
	Instagram
}

fn (mut x InstagramFollowers) items() ! {
	uid := x.api.user_id(x.group(0), true)!
	x.queue_users(x.api.user_followers(uid)!)!
}

struct InstagramFollowing {
	Instagram
}

fn (mut x InstagramFollowing) items() ! {
	uid := x.api.user_id(x.group(0), true)!
	x.queue_users(x.api.user_following(uid)!)!
}

fn (mut x Instagram) queue_users(users Posts) ! {
	users(fn [mut x] (user Value) ! {
		user.set('_extractor', 'InstagramUserExtractor')
		x.yield_queue('${x.root}/${user.at('username')!}', user)!
	})!
}

struct InstagramTag {
	Instagram
}

fn (mut x InstagramTag) items() ! {
	items(mut x)!
}

fn (mut x InstagramTag) metadata() !Value {
	return dict({
		'tag': v(text.unquote(x.group(0)))
	})
}

fn (mut x InstagramTag) posts() !Posts {
	return x.api.tags_media(x.group(0))!
}

struct InstagramInfo {
	Instagram
}

fn (mut x InstagramInfo) items() ! {
	screen_name := x.group(0)
	user := if screen_name.starts_with('id:') {
		x.api.user_by_id(screen_name[3..])!
	} else {
		x.api.user_by_screen_name(screen_name)!
	}

	x.yield_directory(user)!
}

struct InstagramAvatar {
	Instagram
}

fn (mut x InstagramAvatar) items() ! {
	items(mut x)!
}

fn (mut x InstagramAvatar) posts() !Posts {
	mut user := value.none_
	mut avatar := value.none_
	if x.logged_in {
		user_id := x.api.user_id(x.group(0), false)!
		user = x.api.user_by_id(user_id.str())!
		avatar = user.get('hd_profile_pic_url_info')
		if !avatar.truthy() {
			avatar = user.at('hd_profile_pic_versions')!.idx(-1)!
		}
	} else {
		if x.group(0).starts_with('id:') {
			user = x.api.user_by_id(x.group(0)[3..])!
		} else {
			user = x.api.user_by_screen_name(x.group(0))!
			user.set('pk', user.at('id')!)
		}
		mut url := user.get('profile_pic_url_hd')
		if !url.truthy() {
			url = user.at('profile_pic_url')!
		}
		avatar = dict({
			'url':    url
			'width':  v(0)
			'height': v(0)
		})
	}

	mut pk := ''
	mut code := ''
	pic_id := user.get('profile_pic_id')
	if pic_id.truthy() {
		pk = pic_id.as_str('partition')!.all_before('_')
		code = shortcode_from_id(v(pk))!
	} else {
		pk = 'avatar:${user.at('pk')!}'
		code = pk
	}

	return list_posts(v([
		dict({
			'pk':              v(pk)
			'code':            v(code)
			'user':            user
			'caption':         value.none_
			'like_count':      v(0)
			'image_versions2': dict({
				'candidates': v([avatar])
			})
		}),
	]))
}

// Api has the methods of the two APIs that the extractors call.
interface Api {
mut:
	guide(guide_id string) !Value
	guide_media(guide_id string) !Posts
	highlights_media(user_id Value) !Posts
	media(shortcode string) !Posts
	// media_item is `api.media(id)[0]`.
	media_item(id Value) !Value
	reels_media(reel_ids Value) !Value
	reels_tray() !Value
	tags_media(tag string) !Posts
	user_by_id(user_id string) !Value
	user_by_screen_name(screen_name string) !Value
	user_id(screen_name string, check_private bool) !Value
	user_clips(user_id Value) !Posts
	user_collection(collection_id string) !Posts
	user_feed(user_id Value) !Posts
	user_followers(user_id Value) !Posts
	user_following(user_id Value) !Posts
	user_saved() !Posts
	user_tagged(user_id Value) !Posts
}

@[heap]
struct InstagramRestAPI {
	user_cache   bool // whether the users are cached in memory only
	strategy_uid Value
mut:
	extractor &Instagram = unsafe { nil }
}

fn new_rest_api(mut x Instagram) &InstagramRestAPI {
	cache := x.config('user-cache', v(true))
	strategy := x.config('user-strategy')
	return &InstagramRestAPI{
		extractor:    x.instagram()
		user_cache:   !cache.truthy() || cache == v('memory')
		strategy_uid: if !strategy.truthy() {
			v(['search', 'web'])
		} else if strategy.is_str() {
			v(strategy.s.split(','))
		} else {
			strategy
		}
	}
}

fn (mut a InstagramRestAPI) guide(guide_id string) !Value {
	return a.call('/v1/guides/web_info/',
		params: v({
			'guide_id': guide_id
		})
	)!
}

fn (mut a InstagramRestAPI) guide_media(guide_id string) !Posts {
	return a.pagination_guides('/v1/guides/guide/${guide_id}/')
}

fn (mut a InstagramRestAPI) highlights_media(user_id Value) !Posts {
	chunk_size := 5
	return fn [mut a, user_id, chunk_size] (emit Emit) ! {
		mut reel_ids := []Value{}
		for hl in a.highlights_tray(user_id)!.iter()! {
			reel_ids << hl.at('id')!
		}

		order := a.extractor.config('order-posts')
		if order.truthy() {
			if order in [v('desc'), v('reverse')] {
				reel_ids.reverse_in_place()
			} else if order in [v('id'), v('id_asc')] {
				reel_ids = sorted_by_id(reel_ids)!
			} else if order == v('id_desc') {
				reel_ids = sorted_by_id(reel_ids)!.reverse()
			} else if order != v('asc') {
				a.extractor.log.warning("Unknown posts order '${order}'")
			}
		}

		for offset := 0; offset < reel_ids.len; offset += chunk_size {
			reels := a.reels_media(v(reel_ids#[offset..offset + chunk_size].clone()))!
			for reel in reels.iter()! {
				emit(reel)!
			}
		}
	}
}

struct ReelId {
	id  Value
	num Value
}

// sorted_by_id sorts IDs like 'highlight:123' by their numbers.
fn sorted_by_id(reel_ids []Value) ![]Value {
	mut ids := []ReelId{}
	for id in reel_ids {
		ids << ReelId{
			id:  id
			num: v(value.slice(id.str(), 10)).to_int()!
		}
	}
	ids.sort_with_compare(fn (a &ReelId, b &ReelId) int {
		return a.num.compare(b.num) or { 0 }
	})
	return ids.map(it.id)
}

fn (mut a InstagramRestAPI) highlights_tray(user_id Value) !Value {
	return a.call('/v1/highlights/${user_id}/highlights_tray/')!.at('tray')!
}

fn (mut a InstagramRestAPI) media(shortcode string) !Posts {
	code := if shortcode.len_utf8() > 28 { value.slice(shortcode, 0, -28) } else { shortcode }
	return a.pagination('/v1/media/${id_from_shortcode(code)}/info/', new_dict(), false)
}

fn (mut a InstagramRestAPI) media_item(id Value) !Value {
	return value.new_error('TypeError', "'generator' object is not subscriptable")
}

fn (mut a InstagramRestAPI) reels_media(reel_ids Value) !Value {
	data := a.call('/v1/feed/reels_media/',
		params: dict({
			'reel_ids': reel_ids
		})
	)!
	return data.at('reels_media') or {
		if value.error_name(err) == 'KeyError' {
			return exception.auth_required(['authenticated cookies'])
		}
		return err
	}
}

fn (mut a InstagramRestAPI) reels_tray() !Value {
	return a.call('/v1/feed/reels_tray/')!.at('tray')!
}

fn (mut a InstagramRestAPI) tags_media(tag string) !Posts {
	return fn [mut a, tag] (emit Emit) ! {
		sections := a.tags_sections(tag)
		sections(fn [emit] (section Value) ! {
			for media in section.at('layout_content', 'medias')!.iter()! {
				emit(media.at('media')!)!
			}
		})!
	}
}

fn (mut a InstagramRestAPI) tags_sections(tag string) Posts {
	return a.pagination_sections('/v1/tags/${tag}/sections/', dict({
		'include_persistent': v('0')
		'max_id':             value.none_
		'page':               value.none_
		'surface':            v('grid')
		'tab':                v('recent')
	}))
}

fn (mut a InstagramRestAPI) user_by_id(user_id string) !Value {
	return a.extractor.cache('instagram._user_by_id_impl-${user_id}', fn [mut a, user_id] () !Value {
		return a.user_by_id_impl(user_id)!
	},
		mem: a.user_cache
	)!
}

fn (mut a InstagramRestAPI) user_by_id_impl(user_id string) !Value {
	data := a.call('/v1/users/${user_id}/info/', notfound: 'user') or {
		return exception.not_found('user')
	}
	return data.at('user') or { return exception.not_found('user') }
}

fn (mut a InstagramRestAPI) user_by_name(username string) !Value {
	return a.extractor.cache('instagram._user_by_name_impl-${username}', fn [mut a, username] () !Value {
		return a.user_by_name_impl(username)!
	},
		mem: a.user_cache
	)!
}

fn (mut a InstagramRestAPI) user_by_name_impl(username string) !Value {
	data := a.call('/v1/users/web_profile_info/',
		params:   v({
			'username': username
		})
		notfound: 'user'
	) or { return exception.not_found('user') }
	return data.at('data', 'user') or { return exception.not_found('user') }
}

fn (mut a InstagramRestAPI) user_by_search(username string) !Value {
	return a.extractor.cache('instagram._user_by_search_impl-${username}', fn [mut a, username] () !Value {
		return a.user_by_search_impl(username) or { return exception.not_found('user') }
	},
		mem: a.user_cache
	)!
}

fn (mut a InstagramRestAPI) user_by_search_impl(username string) !Value {
	name := text.lower(username)
	data := a.call('https://www.instagram.com/web/search/topsearch/',
		params: v({
			'query': username
		})
	)!
	for result in data.at('users')!.iter()! {
		user := result.at('user')!
		if text.lower(user.at('username')!.as_str('lower')!) == name {
			return user
		}
	}
	return exception.not_found('user')
}

fn (mut a InstagramRestAPI) user_by_web(username string) !Value {
	return a.extractor.cache('instagram._user_by_web_impl-${username}', fn [mut a, username] () !Value {
		return a.user_by_web_impl(username)!
	},
		mem: a.user_cache
	)!
}

fn (mut a InstagramRestAPI) user_by_web_impl(username string) !Value {
	url := 'https://www.instagram.com/' + username

	headers := {
		'Accept':          'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8'
		'Accept-Language': 'en-US,en;q=0.5'
		'Accept-Encoding': 'gzip, deflate, br, zstd'
		'Alt-Used':        'www.instagram.com'
		'Connection':      'keep-alive'
		'Sec-Fetch-Dest':  'document'
		'Sec-Fetch-Mode':  'navigate'
		'Sec-Fetch-Site':  'none'
		'Priority':        'u=0, i'
	}
	if response := a.extractor.request(url, headers: headers) {
		uid := text.extr(response.text(), '"profile_id":"', '"')
		if uid != '' {
			return v({
				'id': uid
			})
		}
	}
	return exception.not_found('user')
}

fn (mut a InstagramRestAPI) user_by_screen_name(screen_name string) !Value {
	for strategy in a.strategy_uid.iter()! {
		name := if strategy.is_str() { strategy.s } else { '' }
		if name !in strategies {
			a.extractor.log.warning('Invalid strategy ${strategy.repr()}')
			continue
		}
		return a.user_by_strategy(name, screen_name) or {
			a.extractor.log.debug('Failed to get user via ${strategy.repr()}')
			continue
		}
	}
	return exception.not_found('user')
}

const strategies = ['search', 'topsearch', 'info', 'web_profile_info', 'api', 'web', 'webpage']

fn (mut a InstagramRestAPI) user_by_strategy(strategy string, screen_name string) !Value {
	return match strategy {
		'search', 'topsearch' { a.user_by_search(screen_name)! }
		'info', 'web_profile_info', 'api' { a.user_by_name(screen_name)! }
		else { a.user_by_web(screen_name)! }
	}
}

fn (mut a InstagramRestAPI) user_id(screen_name string, check_private bool) !Value {
	mut extr := a.extractor
	if screen_name.starts_with('id:') {
		if extr.config('metadata').truthy() {
			extr.user = a.user_by_id(screen_name[3..])!
		}
		return v(screen_name[3..])
	}

	user := a.user_by_screen_name(screen_name)!
	if check_private && user.get('is_private').truthy()
		&& !user.get_or('followed_by_viewer', true).truthy() {
		name := user.at('username')!.as_str('endswith')!
		s := if name.ends_with('s') { '' } else { 's' }
		extr.log.warning("${name}'${s} posts are private")
	}

	extr.assign_user(user)
	return user.at('id')!
}

fn (mut a InstagramRestAPI) user_clips(user_id Value) !Posts {
	return a.pagination_post('/v1/clips/user/', dict({
		'target_user_id':     user_id
		'page_size':          v('50')
		'max_id':             value.none_
		'include_feed_video': v('true')
	}))
}

fn (mut a InstagramRestAPI) user_collection(collection_id string) !Posts {
	return a.pagination('/v1/feed/collection/${collection_id}/posts/', dict({
		'count': v(50)
	}), true)
}

fn (mut a InstagramRestAPI) user_feed(user_id Value) !Posts {
	return a.pagination('/v1/feed/user/${user_id}/', dict({
		'count': v(30)
	}), false)
}

fn (mut a InstagramRestAPI) user_followers(user_id Value) !Posts {
	return a.pagination_following('/v1/friendships/${user_id}/followers/', dict({
		'count': v(12)
	}))
}

fn (mut a InstagramRestAPI) user_following(user_id Value) !Posts {
	return a.pagination_following('/v1/friendships/${user_id}/following/', dict({
		'count': v(12)
	}))
}

fn (mut a InstagramRestAPI) user_saved() !Posts {
	return a.pagination('/v1/feed/saved/posts/', dict({
		'count': v(50)
	}), true)
}

fn (mut a InstagramRestAPI) user_tagged(user_id Value) !Posts {
	return a.pagination('/v1/usertags/${user_id}/feed/', dict({
		'count': v(20)
	}), false)
}

fn (mut a InstagramRestAPI) call(endpoint string, args RequestArgs) !Value {
	mut extr := a.extractor

	url := if endpoint[0] == `/` { api_root + endpoint } else { endpoint }
	return extr.request_json(url, RequestArgs{
		...args
		headers: {
			'Accept':           '*/*'
			'X-CSRFToken':      extr.csrf_token
			'X-IG-App-ID':      '936619743392459'
			'X-ASBD-ID':        '129477'
			'X-IG-WWW-Claim':   extr.www_claim
			'X-Requested-With': 'XMLHttpRequest'
			'Connection':       'keep-alive'
			'Referer':          extr.root + '/'
			'Sec-Fetch-Dest':   'empty'
			'Sec-Fetch-Mode':   'cors'
			'Sec-Fetch-Site':   'same-origin'
		}
	})!
}

fn (mut a InstagramRestAPI) pagination(endpoint string, params Value, media bool) Posts {
	return fn [mut a, endpoint, params, media] (emit Emit) ! {
		mut extr := a.extractor
		params.set('max_id', extr.init_cursor())

		for {
			data := a.call(endpoint, params: params)!

			for item in data.at('items')!.iter()! {
				if media {
					emit(item.at('media')!)!
				} else {
					emit(item)!
				}
			}

			if !data.get('more_available').truthy() {
				extr.update_cursor(value.none_)
				return
			}
			params.set('max_id', extr.update_cursor(data.at('next_max_id')!))
		}
	}
}

fn (mut a InstagramRestAPI) pagination_post(endpoint string, params Value) Posts {
	return fn [mut a, endpoint, params] (emit Emit) ! {
		mut extr := a.extractor
		params.set('max_id', extr.init_cursor())

		for {
			data := a.call(endpoint, method: 'POST', data: params)!

			for item in data.at('items')!.iter()! {
				emit(item.at('media')!)!
			}

			info := data.at('paging_info')!
			if !info.get('more_available').truthy() {
				extr.update_cursor(value.none_)
				return
			}
			params.set('max_id', extr.update_cursor(info.at('max_id')!))
		}
	}
}

fn (mut a InstagramRestAPI) pagination_sections(endpoint string, params Value) Posts {
	return fn [mut a, endpoint, params] (emit Emit) ! {
		mut extr := a.extractor
		params.set('max_id', extr.init_cursor())

		for {
			info := a.call(endpoint, method: 'POST', data: params)!

			for section in info.at('sections')!.iter()! {
				emit(section)!
			}

			if !info.get('more_available').truthy() {
				extr.update_cursor(value.none_)
				return
			}
			params.set('page', info.at('next_page')!)
			params.set('max_id', extr.update_cursor(info.at('next_max_id')!))
		}
	}
}

fn (mut a InstagramRestAPI) pagination_guides(endpoint string) Posts {
	return fn [mut a, endpoint] (emit Emit) ! {
		mut extr := a.extractor
		params := dict({
			'max_id': extr.init_cursor()
		})

		for {
			data := a.call(endpoint, params: params)!

			for item in data.at('items')!.iter()! {
				for media in item.at('media_items')!.iter()! {
					emit(media)!
				}
			}

			next_max_id := data.get('next_max_id')
			if !next_max_id.truthy() {
				extr.update_cursor(value.none_)
				return
			}
			params.set('max_id', extr.update_cursor(next_max_id))
		}
	}
}

fn (mut a InstagramRestAPI) pagination_following(endpoint string, params Value) Posts {
	return fn [mut a, endpoint, params] (emit Emit) ! {
		mut extr := a.extractor
		// text.parse_int() is too small for cursors like '3414259811154179155_25025320'
		cursor := extr.init_cursor()
		params.set('max_id', if cursor.truthy() { cursor.to_int() or { v(0) } } else { v(0) })

		for {
			data := a.call(endpoint, params: params)!

			for user in data.at('users')!.iter()! {
				emit(user)!
			}

			next_max_id := data.get('next_max_id')
			if !next_max_id.truthy() {
				extr.update_cursor(value.none_)
				return
			}
			params.set('max_id', extr.update_cursor(next_max_id))
		}
	}
}

@[heap]
struct InstagramGraphqlAPI {
mut:
	extractor &Instagram
	rest      &InstagramRestAPI
}

fn new_graphql_api(mut x Instagram) &InstagramGraphqlAPI {
	return &InstagramGraphqlAPI{
		extractor: x.instagram()
		rest:      new_rest_api(mut x)
	}
}

fn unsupported() IError {
	return exception.abort('Unsupported with GraphQL API')
}

// no_attribute is the error for what upstream's class does not have.
fn no_attribute(name string) IError {
	return value.new_error('AttributeError', "'InstagramGraphqlAPI' object has no attribute '${name}'")
}

fn (mut a InstagramGraphqlAPI) guide(guide_id string) !Value {
	return unsupported()
}

fn (mut a InstagramGraphqlAPI) guide_media(guide_id string) !Posts {
	return unsupported()
}

fn (mut a InstagramGraphqlAPI) highlights_media(user_id Value) !Posts {
	return unsupported()
}

fn (mut a InstagramGraphqlAPI) reels_media(reel_ids Value) !Value {
	return unsupported()
}

fn (mut a InstagramGraphqlAPI) user_collection(collection_id string) !Posts {
	return unsupported()
}

fn (mut a InstagramGraphqlAPI) user_saved() !Posts {
	return unsupported()
}

fn (mut a InstagramGraphqlAPI) reels_tray() !Value {
	return no_attribute('reels_tray')
}

fn (mut a InstagramGraphqlAPI) user_followers(user_id Value) !Posts {
	return no_attribute('user_followers')
}

fn (mut a InstagramGraphqlAPI) user_following(user_id Value) !Posts {
	return no_attribute('user_following')
}

fn (mut a InstagramGraphqlAPI) user_by_screen_name(screen_name string) !Value {
	return a.rest.user_by_screen_name(screen_name)!
}

fn (mut a InstagramGraphqlAPI) user_by_id(user_id string) !Value {
	return a.rest.user_by_id(user_id)!
}

fn (mut a InstagramGraphqlAPI) user_id(screen_name string, check_private bool) !Value {
	return a.rest.user_id(screen_name, check_private)!
}

fn (mut a InstagramGraphqlAPI) highlights_tray(user_id Value) ![]Value {
	query_hash := 'd4d88dc1500312af6f937f7b804c68c3'
	variables := dict({
		'user_id':                   user_id
		'include_chaining':          v(false)
		'include_reel':              v(false)
		'include_suggested_users':   v(false)
		'include_logged_out_extras': v(true)
		'include_highlight_reels':   v(true)
		'include_live_status':       v(false)
	})
	edges := a.call(query_hash, variables)!.at('user', 'edge_highlight_reels', 'edges')!
	mut nodes := []Value{}
	for edge in edges.iter()! {
		nodes << edge.at('node')!
	}
	return nodes
}

fn (mut a InstagramGraphqlAPI) media(shortcode string) !Posts {
	return list_posts(a.media_list(v(shortcode))!)
}

fn (mut a InstagramGraphqlAPI) media_item(id Value) !Value {
	return a.media_list(id)!.idx(0)!
}

fn (mut a InstagramGraphqlAPI) media_list(shortcode Value) !Value {
	query_hash := '9f8827793ef34641b2fb195d4d41151c'
	variables := dict({
		'shortcode':             shortcode
		'child_comment_count':   v(3)
		'fetch_comment_count':   v(40)
		'parent_comment_count':  v(24)
		'has_threaded_comments': v(true)
	})
	data := a.call(query_hash, variables)!
	if !data.is_dict() {
		return value.new_error('AttributeError', "'${data.type_name()}' object has no attribute 'get'")
	}
	media := data.get('shortcode_media')
	return if media.truthy() { v([media]) } else { new_list() }
}

fn (mut a InstagramGraphqlAPI) tags_media(tag string) !Posts {
	query_hash := '9b498c08113f1e09617a1703c22b2f32'
	variables := dict({
		'tag_name': v(text.unescape(tag))
		'first':    v(24)
	})
	return a.pagination(query_hash, variables, 'hashtag', 'edge_hashtag_to_media')
}

fn (mut a InstagramGraphqlAPI) user_clips(user_id Value) !Posts {
	return a.user_pagination('bc78b344a68ed16dd5d7f264681c4c76', user_id)
}

fn (mut a InstagramGraphqlAPI) user_feed(user_id Value) !Posts {
	return a.user_pagination('69cba40317214236af40e7efa697781d', user_id)
}

fn (mut a InstagramGraphqlAPI) user_tagged(user_id Value) !Posts {
	return a.user_pagination('be13233562af2d229b008d2976b998b5', user_id)
}

fn (mut a InstagramGraphqlAPI) user_pagination(query_hash string, user_id Value) Posts {
	return a.pagination(query_hash, dict({
		'id':    user_id
		'first': v(24)
	}), 'user', '')
}

fn (mut a InstagramGraphqlAPI) call(query_hash string, variables Value) !Value {
	mut extr := a.extractor

	url := 'https://www.instagram.com/graphql/query/'
	params := v({
		'query_hash': query_hash
		'variables':  util.json_dumps(variables)
	})
	headers := {
		'Accept':           '*/*'
		'X-CSRFToken':      extr.csrf_token
		'X-Instagram-AJAX': '1006267176'
		'X-IG-App-ID':      '936619743392459'
		'X-ASBD-ID':        '198387'
		'X-IG-WWW-Claim':   extr.www_claim
		'X-Requested-With': 'XMLHttpRequest'
		'Referer':          extr.root + '/'
	}
	return extr.request_json(url, params: params, headers: headers)!.at('data')!
}

// pagination goes through the pages of `key_data`. Its posts are in `key_edge`, or in its first value.
fn (mut a InstagramGraphqlAPI) pagination(query_hash string, variables Value, key_data string, key_edge string) Posts {
	return fn [mut a, query_hash, variables, key_data, key_edge] (emit Emit) ! {
		mut extr := a.extractor
		variables.set('after', extr.init_cursor())

		for {
			mut data := a.call(query_hash, variables)!.at(key_data)!
			if key_edge != '' {
				data = data.at(key_edge)!
			} else if data.is_dict() {
				data = data.values()[0] or {
					return value.new_error('RuntimeError', 'generator raised StopIteration')
				}
			} else {
				return value.new_error('AttributeError', "'${data.type_name()}' object has no attribute 'values'")
			}

			for edge in data.at('edges')!.iter()! {
				emit(edge.at('node')!)!
			}

			info := data.at('page_info')!
			if !info.at('has_next_page')!.truthy() {
				extr.update_cursor(value.none_)
				return
			} else if !data.at('edges')!.truthy() {
				// upstream means to raise "USER's posts are private" here, but its class has no `exc`
				return no_attribute('exc')
			}

			variables.set('after', extr.update_cursor(info.at('end_cursor')!))
		}
	}
}

// These two do not use util.bdecode() and util.bencode(), because the ID of a shortcode with more
// than 10 characters can have more than 64 bits.
fn id_from_shortcode(shortcode string) big.Integer {
	base := big.integer_from_int(alphabet.len)
	mut num := big.zero_int
	for c in shortcode.runes() {
		digit := if c < 0x80 { alphabet.index_u8(u8(c)) } else { -1 }
		num = num * base + big.integer_from_int(digit)
	}
	return num
}

fn shortcode_from_id(post_id Value) !string {
	base := big.integer_from_int(alphabet.len)
	mut num := post_id.to_int()!.big()
	mut data := []u8{}
	for num > big.zero_int {
		quotient, remainder := num.div_mod(base)
		data << alphabet[remainder.int()]
		num = quotient
	}
	return data.reverse().bytestr()
}
