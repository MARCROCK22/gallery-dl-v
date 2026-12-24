// Copyright 2018-2020 Leonardo Taccari
// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.instagram.com/
module instagram

import math.big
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
		new:         fn () Site {
			return &InstagramShare{}
		}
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
		new:         fn () Site {
			return &InstagramPhotos{}
		}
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
		new:         fn () Site {
			return &InstagramReposts{}
		}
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
		new:         fn () Site {
			return &InstagramHighlightsCovers{}
		}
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

const queries = {
	'PolarisProfilePostsTabContentQuery_connection':  '28544666141895803'
	'PolarisProfileReelsTabContentQuery_connection':  '29285972954340351'
	'PolarisProfileTaggedTabContentQuery_connection': '28474042942277898'
	'PolarisProfileRepostsTabContentRefetchQuery':    '39686700687609779'
	'PolarisProfileStoryHighlightsTrayContentQuery':  '26970053832668570'
	'PolarisPostActionLoadPostQueryShortcodeQuery':   '29484480264496033'
	'PolarisStoriesV3ReelPageGalleryQuery':           '29306733562261201'
	'PolarisStoriesV3TrayContainerQuery':             '38657722893875056'
	'PolarisProfilePageContentQuery':                 '28717443601247930'
}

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
	api              &InstagramAPI = unsafe { nil }
	www_claim        string        = '0'
	csrf_token       string
	logged_in        bool = true
	cursor           Value
	cursor_update    bool = true // false when the option 'cursor' turns _update_cursor() off
	user             Value
	highlight_covers bool
	static_video     bool
	warn_video       bool
	warn_image       int
	videos_dash      bool
	audio            bool
	previews_audio   bool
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

	wd := x.config('wd', v(false))
	if !wd.truthy() {
		x.cookies.delete('wd', x.cookies_domain)
	} else if wd.is_str() {
		x.cookies.set('wd', wd.s, x.cookies_domain)
	}

	x.api = new_api(mut x)

	x.highlight_covers = x.config('covers').truthy()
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

	audio := x.config('audio', v(false))
	x.audio = audio.truthy()
	audio_dash := x.audio && audio != v('merged')

	mut previews := x.config('previews', v(false))
	if !previews.truthy() {
		previews = new_list()
	} else if previews.is_str() {
		previews = v(previews.s.split(','))
	} else if !previews.is_list() {
		previews = v(['video', 'audio'])
	}
	previews_video := previews.contains('video')
	x.previews_audio = previews.contains('audio')

	pinned := x.config('pinned', v(true)).truthy()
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

	posts(fn [mut s, mut x, data, videos, previews_video, audio_dash, pinned, reverse, videos_headers] (item Value) ! {
		post := x.parse_post(item, s.extract_pinned(item))!

		if !pinned && post.get('pinned').truthy() {
			x.log.debug('${post.get('post_id')}: Skipping pinned post')
			return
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
				if x.audio {
					file.set('_http_headers', videos_headers)
					text.nameext_from_url(url.str(), file)
					if audio_dash && file.has('_ytdl_manifest_data') {
						file.set('_fallback', v([url]))
						file.set('_ytdl_manifest', 'dash')
						url = v('ytdl:${post.at('post_url')!}${file.at('num')!}.m4a')
					}
					x.yield_url(url.str(), file)!
				}
				if !x.previews_audio || !file.get('display_url').truthy() {
					continue
				}
				file.set('media_id', '${file.at('media_id')!}p')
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
					file.set('media_id', '${file.at('media_id')!}p')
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

// posts_expand gets the posts that have not all of their data in a list.
fn (mut x Instagram) posts_expand(posts Posts) Posts {
	return fn [mut x, posts] (emit Emit) ! {
		all := x.config('metadata').truthy()
		posts(fn [mut x, emit, all] (post Value) ! {
			if !all && post.get('product_type') == v('feed') {
				emit(post)!
				return
			}
			for media in x.api.media(post.at('code')!.str())!.iter()! {
				emit(media)!
			}
		})!
	}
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

	csrf_token := response.cookies.get_or('csrftoken', '')
	if csrf_token != '' {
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

// expires_after is `timestamp + 86400`.
fn expires_after(timestamp Value) !Value {
	if timestamp.is_int() {
		return v(timestamp.int() + 86400)
	} else if timestamp.is_float() {
		return v(timestamp.f64() + 86400)
	} else if timestamp.is_str() {
		return value.new_error('TypeError', 'can only concatenate str (not "int") to str')
	}
	return value.new_error('TypeError', "unsupported operand type(s) for +: '${timestamp.type_name()}' and 'int'")
}

// parse_post makes the metadata of a post. `pinned` is what extract_pinned() finds in it.
fn (mut x Instagram) parse_post(post Value, pinned Value) !Value {
	mut data := new_dict()
	mut items := new_list()
	mut owner := post.get('user').or_(new_dict())
	if post.has('items') { // story or highlight
		items = post.at('items')!
		owner = owner.or_(x.user).or_(new_dict())
		prefix, _, reel_id := text.rpartition(post.at('id')!.str(), ':')
		mut post_url := '${x.root}/stories/highlights/${reel_id}/'
		mut expires := value.none_
		mut reel_type := 'highlight'
		if prefix == '' && post.get('reel_type') != v('highlight_reel') {
			post_url = '${x.root}/stories/${owner.get('username')}/'
			expires = expires_after(post.at('seen')!)!
			reel_type = 'story'
		}
		data = dict({
			'user':           owner
			'expires':        v(dt.parse_ts(expires))
			'post_id':        v(reel_id)
			'post_shortcode': v(shortcode_from_id(v(reel_id))!)
			'post_url':       v(post_url)
			'type':           v(reel_type)
		})
		title := post.get('title')
		if title.truthy() {
			data.set('highlight_title', title)
		}
		if !post.get('seen').truthy() {
			post.set('seen', post.get('latest_reel_media'))
		}
		cover := post.get('cover_media')
		if x.highlight_covers && cover.truthy() {
			mut img := cover.get('full_image_version').or_(cover.get('cropped_image_version'))
			if img.truthy() {
				img = img.copy()
				img.setdefault('width', 0)
				img.setdefault('height', 0)
				// With 'split', or the URL of a single story, gallery-dl has a tuple here and fails.
				items.insert(0, dict({
					'pk':              v(reel_id + '_cover')
					'code':            v(shortcode_from_id(v(reel_id))!)
					'type':            v('cover')
					'taken_at':        post.at('seen')!
					'image_versions2': dict({
						'candidates': v([img])
					})
				}))
			}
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
			location_id := location.get('pk').or_(location.get('id'))
			name := location.get('name').or_(v(''))
			short_name := location.get('short_name').or_(name).as_str('replace')!
			slug := text.lower(short_name.replace(' ', '-'))
			data.set('location_id', location_id)
			data.set('location_name', name)
			data.set('location_slug', slug)
			data.set('location_url', '${x.root}/explore/locations/${location_id}/${slug}/')
		}

		coauthors := post.get('coauthor_producers')
		if coauthors.truthy() {
			mut users := []Value{}
			for user in coauthors.iter()! {
				users << dict({
					'id':        user.get('pk').or_(user.get('id'))
					'username':  user.get('username')
					'full_name': user.get('full_name')
				})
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

	data.set('owner_id', owner.get('id').or_(owner.get('pk')))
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

		mut manifest := item.get('video_dash_manifest')
		if !x.static_video && manifest.truthy() {
			framerate := text.extr(manifest.str(), 'frameRate="', '"')
			numerator, _, denominator := text.partition(framerate, '/')
			if framerate != '' && numerator == denominator {
				item.delete('video_versions')
				item.set('original_width', image.at('width')!)
				item.set('original_height', image.at('height')!)
			}
		}

		width_orig := item.get_or('original_width', 0)
		height_orig := item.get_or('original_height', 0)

		mut video := value.none_
		mut width := value.none_
		mut height := value.none_
		video_versions := item.get('video_versions')
		if video_versions.truthy() {
			video = video_versions.idx(-1)!
			if manifest.truthy() && x.videos_dash {
				width = width_orig
				height = height_orig
			} else {
				width = video.get('width').or_(width_orig)
				height = video.get('height').or_(height_orig)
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
			manifest = value.none_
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
			'likes':           item.get('like_count')
			'comments':        item.get('comment_count')
			'shares':          item.get('reshare_count').or_(item.get('media_repost_count'))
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
		if item.has('play_count') {
			media.set('views', item.at('play_count')!)
		}
		if item.has('video_duration') {
			media.set('duration', item.at('video_duration')!)
		}
		if item.has('expiring_at') {
			media.set('expires', dt.parse_ts(item.at('expiring_at')!))
		}
		if item.has('subscription_media_visibility') {
			media.set('subscription', item.at('subscription_media_visibility')!)
		} else if item.get('audience') == v('fan_club') {
			media.set('subscription', true)
		}
		if item.has('audience') {
			media.set('audience', item.at('audience')!)
		}

		extract_tagged_users(item, media)!
		files.push(media)

		stickers := item.get('story_music_stickers')
		if stickers.truthy() {
			if info := stickers.idx(0) {
				audio := x.extract_audio(item, media, info) or {
					x.log.traceback(err)
					value.none_
				}
				if audio.truthy() {
					audio.set('num', num)
					files.push(audio)
				}
			} else {
				x.log.traceback(err)
			}
		}
	}

	metadata := post.get('music_metadata')
	if metadata.truthy() {
		num = x.add_audio(files, num, post, data, metadata.get('music_info')) or {
			x.log.traceback(err)
			num
		}
	}

	clips := post.get('clips_metadata')
	if clips.truthy() {
		num = x.add_audio(files, num, post, data, clips) or {
			x.log.traceback(err)
			num
		}
	}

	if post.has('subscription_media_visibility') {
		data.set('subscription', post.at('subscription_media_visibility')!)
	}
	if !data.has('type') {
		if items.len() == 1 && files.len() > 0 && files.idx(0)!.get('video_url').truthy() {
			data.set('type', 'reel')
			data.set('post_url', '${x.root}/reel/${post.at('code')!}/')
		} else {
			data.set('type', 'post')
			data.set('post_url', '${x.root}/p/${post.at('code')!}/')
		}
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
		for sticker in stickers.iter()! {
			user := sticker.at('bloks_sticker', 'sticker_data', 'ig_mention') or { continue }
			if !user.is_dict() {
				continue
			}
			tagged_users.push(dict({
				'id':        user.get('account_id')
				'username':  user.get('username')
				'full_name': user.get('full_name')
			}))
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

fn is_reel(post Value) bool {
	product_type := post.get('product_type').or_(post.get('media_product_type'))
	return product_type == v('clips') || post.get('subtype_name_for_REST__') == v('XDTClipsMedia')
		|| post.has('clips_metadata')
}

fn (mut x Instagram) extract_pinned(post Value) Value {
	return post.get('timeline_pinned_user_ids').or_(post.get('clips_tab_pinned_user_ids')).or_(value.tuple([]))
}

// pinned_of is `post[key]`, or () without one.
fn pinned_of(post Value, key string) Value {
	return post.get_or(key, value.tuple([]))
}

// add_audio adds the music of a post to its files, if there is any, and returns the number of the last
// file. `num` is 0 without any item.
fn (mut x Instagram) add_audio(files Value, num int, src Value, dest Value, info Value) !int {
	audio := x.extract_audio(src, dest, info)!
	if !audio.truthy() {
		return num
	}
	if num == 0 {
		return value.new_error('UnboundLocalError', "local variable 'num' referenced before assignment")
	}
	audio.set('num', num + 1)
	files.push(audio)
	return num + 1
}

fn (mut x Instagram) extract_audio(src Value, dest Value, info Value) !Value {
	if !info.truthy() {
		return value.none_
	}
	audio := info.get('music_asset_info').or_(info.get('original_sound_info'))
	if !audio.truthy() {
		return value.none_
	}
	cinfo := info.get('music_consumption_info').or_(audio)

	title := audio.get('title').or_(audio.get('original_audio_title'))
	dest.set('audio_title', title)
	milliseconds := audio.get_or('duration_in_ms', 0)
	if !milliseconds.is_number() {
		return value.new_error('TypeError', "unsupported operand type(s) for /: '${milliseconds.type_name()}' and 'int'")
	}
	duration := milliseconds.f64() / 1000
	dest.set('audio_duration', duration)
	user := audio.get('ig_artist').or_(cinfo.get('ig_artist'))
	dest.set('audio_user', user)

	mut artist := value.none_
	mut timestamps := value.none_
	parts := audio.get('audio_parts')
	if parts.truthy() {
		artist = new_list()
		timestamps = new_list()
		for part in parts.iter()! {
			name := part.get('display_artist')
			if name.truthy() {
				artist.push(name)
			}
			timestamps.push(part.get('parent_start_time_in_ms'))
		}
	} else {
		artist = audio.get('display_artist').or_(cinfo.get('display_artist'))
		timestamps = audio.get('highlight_start_times_in_ms')
	}
	dest.set('audio_artist', artist)
	dest.set('audio_timestamps', timestamps)

	url := audio.get('progressive_download_url')
	if !url.truthy() {
		return value.none_
	}
	if !x.audio && !(x.previews_audio && audio.get('cover_artwork_uri').truthy()) {
		return value.none_
	}

	audio_id := audio.get('id').or_(audio.get('audio_asset_id')).or_(v(0))
	file := dict({
		'date':             v(dt.parse_ts(src.get('taken_at')))
		'media_id':         audio_id
		'shortcode':        v(shortcode_from_id(audio_id)!)
		'display_url':      audio.get('cover_artwork_uri')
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

	manifest := audio.get('dash_manifest')
	if manifest.truthy() {
		file.set('_ytdl_manifest_data', manifest)
	}
	return file
}

fn (mut x Instagram) init_cursor() Value {
	cursor := x.config('cursor', v(true))
	if cursor.is_bool() && cursor.truthy() {
		return value.none_
	} else if !cursor.truthy() {
		x.cursor_update = false
		return value.none_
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

fn (mut x Instagram) assign_user(user Value) ! {
	x.user = user

	if !user.is_dict() {
		return value.new_error('TypeError', "'${user.type_name()}' object does not support item assignment")
	}
	for count in counts {
		user.set(count[0], user.pop(count[1]).at('count') or { v(0) })
	}
}

struct InstagramShare {
	Instagram
}

fn (mut x InstagramShare) items() ! {
	url := text.ensure_http_scheme(x.url)
	headers := {
		'Sec-Fetch-Dest': 'empty'
		'Sec-Fetch-Mode': 'navigate'
		'Sec-Fetch-Site': 'same-origin'
	}
	location := x.request_location(url, headers: headers)!
	name := if location.contains('/stories/') {
		'InstagramStoriesExtractor'
	} else {
		'InstagramPostExtractor'
	}
	x.yield_queue(location, v({
		'_extractor': name
	}))!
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
	if x.logged_in {
		return list_posts(x.api.media(x.group(1))!)
	}
	return x.api.media_legacy(x.group(1))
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
		['InstagramHighlightsCoversExtractor', base + 'highlights/covers/'],
		['InstagramPostsExtractor', base + 'posts/'],
		['InstagramPhotosExtractor', base + 'photos/'],
		['InstagramReelsExtractor', base + 'reels/'],
		['InstagramTaggedExtractor', base + 'tagged/'],
		['InstagramRepostsExtractor', base + 'reposts/'],
	], default: ['posts'])!
}

struct InstagramPosts {
	Instagram
}

fn (mut x InstagramPosts) items() ! {
	items(mut x)!
}

fn (mut x InstagramPosts) posts() !Posts {
	return x.api.user_feed(x.group(0))!
}

fn (mut x InstagramPosts) extract_pinned(post Value) Value {
	return pinned_of(post, 'timeline_pinned_user_ids')
}

struct InstagramPhotos {
	Instagram
}

fn (mut x InstagramPhotos) items() ! {
	items(mut x)!
}

fn (mut x InstagramPhotos) posts() !Posts {
	return fn [mut x] (emit Emit) ! {
		posts := x.api.user_feed(x.group(0))!
		posts(fn [emit] (post Value) ! {
			if !is_reel(post) {
				emit(post)!
			}
		})!
	}
}

struct InstagramReels {
	Instagram
}

fn (mut x InstagramReels) items() ! {
	items(mut x)!
}

fn (mut x InstagramReels) posts() !Posts {
	return fn [mut x] (emit Emit) ! {
		reels := x.api.user_reels(x.group(0))!
		reels(fn [mut x, emit] (reel Value) ! {
			for media in x.api.media(reel.at('media', 'code')!.str())!.iter()! {
				emit(media)!
			}
		})!
	}
}

fn (mut x InstagramReels) extract_pinned(post Value) Value {
	return pinned_of(post, 'clips_tab_pinned_user_ids')
}

struct InstagramTagged {
	Instagram
}

fn (mut x InstagramTagged) items() ! {
	items(mut x)!
}

fn (mut x InstagramTagged) metadata() !Value {
	user := x.api.user(x.group(0), true)!
	return dict({
		'tagged_owner_id':  user.at('id')!
		'tagged_username':  user.at('username')!
		'tagged_full_name': user.get('full_name')
	})
}

fn (mut x InstagramTagged) posts() !Posts {
	return x.posts_expand(x.api.user_tagged(x.group(0))!)
}

struct InstagramReposts {
	Instagram
}

fn (mut x InstagramReposts) items() ! {
	items(mut x)!
}

fn (mut x InstagramReposts) posts() !Posts {
	return x.posts_expand(x.api.user_reposts(x.group(0))!)
}

struct InstagramSaved {
	Instagram
}

fn (mut x InstagramSaved) items() ! {
	items(mut x)!
}

fn (mut x InstagramSaved) posts() !Posts {
	return x.api.user_saved()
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
	return x.api.user_collection(x.group(2))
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
			util.b64decode(x.group(3))!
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
		x.api.user(x.group(1), true)!.at('id')!
	}
	reels := new_list()
	media := x.api.reels_media([reel_id])
	media(fn [reels] (reel Value) ! {
		reels.push(reel)
	})!

	if !reels.truthy() {
		return list_posts(reels)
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

struct InstagramHighlightsCovers {
	Instagram
}

fn (mut x InstagramHighlightsCovers) items() ! {
	items(mut x)!
}

fn (mut x InstagramHighlightsCovers) posts() !Posts {
	x.highlight_covers = true
	tray := x.api.highlights_tray(x.group(0))!
	for highlight in tray {
		highlight.set('items', new_list())
	}
	return list_posts(v(tray))
}

struct InstagramHighlights {
	Instagram
}

fn (mut x InstagramHighlights) items() ! {
	items(mut x)!
}

fn (mut x InstagramHighlights) posts() !Posts {
	chunk_size := 5
	return fn [mut x, chunk_size] (emit Emit) ! {
		mut reel_ids := []Value{}
		for highlight in x.api.highlights_tray(x.group(0))! {
			reel_ids << highlight.at('id')!
		}

		order := x.config('order-posts')
		if order.truthy() {
			if order in [v('desc'), v('reverse')] {
				reel_ids.reverse_in_place()
			} else if order in [v('id'), v('id_asc')] {
				reel_ids = sorted_by_id(reel_ids)!
			} else if order == v('id_desc') {
				reel_ids = sorted_by_id(reel_ids)!.reverse()
			} else if order != v('asc') {
				x.log.warning("Unknown posts order '${order}'")
			}
		}

		for offset := 0; offset < reel_ids.len; offset += chunk_size {
			reels := x.api.reels_media(reel_ids#[offset..offset + chunk_size].clone())
			reels(emit)!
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

struct InstagramFollowers {
	Instagram
}

fn (mut x InstagramFollowers) items() ! {
	uid := x.api.user(x.group(0), true)!.at('id')!
	x.queue_users(x.api.user_followers(uid))!
}

struct InstagramFollowing {
	Instagram
}

fn (mut x InstagramFollowing) items() ! {
	uid := x.api.user(x.group(0), true)!.at('id')!
	x.queue_users(x.api.user_following(uid))!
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
	return x.api.tags_media(x.group(0))
}

struct InstagramInfo {
	Instagram
}

fn (mut x InstagramInfo) items() ! {
	user := x.api.user(x.group(0), false)!
	x.yield_directory(user.copy())!
}

struct InstagramAvatar {
	Instagram
}

fn (mut x InstagramAvatar) items() ! {
	items(mut x)!
}

fn (mut x InstagramAvatar) posts() !Posts {
	user := x.api.user(x.group(0), false)!
	mut avatar := user.get('hd_profile_pic_url_info')
	if !avatar.truthy() {
		avatar = user.at('hd_profile_pic_versions')!.idx(-1)!
	}
	avatar.setdefault('width', 0)
	avatar.setdefault('height', 0)

	mut pk := ''
	mut code := ''
	pic_id := user.get('profile_pic_id')
	if pic_id.truthy() {
		pk = pic_id.as_str('partition')!.all_before('_')
		code = shortcode_from_id(v(pk))!
	} else {
		pk = text.rextr(avatar.at('url')!.as_str('rindex')!, '/', '_n.')
		if pk == '' {
			pk = 'avatar:${user.at('pk')!}'
		}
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

@[heap]
struct InstagramAPI {
	user_cache_mem bool // whether the users are cached in memory only
	user_cache_exp int
mut:
	extractor &Instagram
}

fn new_api(mut x Instagram) &InstagramAPI {
	cache := x.config('user-cache', v(true))
	mem := !cache.truthy() || cache == v('memory')
	mut exp := 0
	if !mem && cache.is_str() {
		_, _, seconds := text.partition(cache.s, ':')
		exp = int(text.parse_int(seconds))
	}
	return &InstagramAPI{
		extractor:      x.instagram()
		user_cache_mem: mem
		user_cache_exp: exp
	}
}

// get is Python's data.get(key) for a value of a response: an AttributeError when it is not a dict.
fn get(data Value, key string) !Value {
	if !data.is_dict() {
		return value.new_error('AttributeError', "'${data.type_name()}' object has no attribute 'get'")
	}
	return data.get(key)
}

fn (mut a InstagramAPI) highlights_tray(handle string) ![]Value {
	variables := dict({
		'user_id': v(a.user(handle, true)!.at('id')!.str())
	})

	result := a.call_graphql('PolarisProfileStoryHighlightsTrayContentQuery', variables)!
	mut nodes := []Value{}
	for edge in result.at('highlights', 'edges')!.iter()! {
		nodes << edge.at('node')!
	}
	return nodes
}

fn (mut a InstagramAPI) reels_media(reel_ids []Value) Posts {
	variables := dict({
		'initial_reel_id': reel_ids[0]
		'reel_ids':        v(reel_ids)
		'first':           v(3)
		'last':            v(2)
	})

	return a.pagination_graphql('PolarisStoriesV3ReelPageGalleryQuery', variables, 'xdt_api__v1__feed__reels_media__connection',
		'')
}

fn (mut a InstagramAPI) reels_tray() !Value {
	variables := dict({
		'data':               dict({
			'is_following_feed': v(false)
			'reason':            v('web_home')
		})
		'suggestedUsersData': dict({
			'max_id':                v('')
			'max_number_to_display': v(0)
			'module':                v('stories_tray')
			'paginate':              v(false)
		})
	})
	return a.call_graphql('PolarisStoriesV3TrayContainerQuery', variables)!.at('xdt_api__v1__feed__reels_tray',
		'tray')!
}

// public_shortcode is the shortcode of a private post without the key that follows it.
fn public_shortcode(shortcode string) string {
	return if shortcode.len_utf8() > 28 { value.slice(shortcode, 0, -28) } else { shortcode }
}

fn (mut a InstagramAPI) media(shortcode string) !Value {
	variables := dict({
		'shortcode': v(public_shortcode(shortcode))
	})
	return a.call_graphql('PolarisPostActionLoadPostQueryShortcodeQuery', variables)!.at('xdt_api__v1__media__shortcode__web_info',
		'items')!
}

fn (mut a InstagramAPI) media_legacy(shortcode string) Posts {
	endpoint := '/v1/media/${id_from_shortcode(public_shortcode(shortcode))}/info/'
	return a.pagination(endpoint, new_dict(), cursor: false)
}

fn (mut a InstagramAPI) tags_media(tag string) Posts {
	return fn [mut a, tag] (emit Emit) ! {
		sections := a.tags_sections(tag)
		sections(fn [emit] (section Value) ! {
			for media in section.at('layout_content', 'medias')!.iter()! {
				emit(media.at('media')!)!
			}
		})!
	}
}

fn (mut a InstagramAPI) tags_sections(tag string) Posts {
	return a.pagination_sections('/v1/tags/${tag}/sections/', dict({
		'include_persistent': v('0')
		'max_id':             value.none_
		'page':               value.none_
		'surface':            v('grid')
		'tab':                v('recent')
	}))
}

fn (mut a InstagramAPI) user_by_id(user_id string) !Value {
	return a.extractor.cache('instagram._user_by_id_impl-${user_id}', fn [mut a, user_id] () !Value {
		return a.user_by_id_impl(user_id)!
	},
		exp: a.user_cache_exp
		mem: a.user_cache_mem
	)!
}

fn (mut a InstagramAPI) user_by_id_impl(user_id string) !Value {
	return a.profile_page(user_id) or {
		if exception.is_a(err, .control) {
			return err
		}
		a.extractor.log.traceback(err)
		return exception.not_found('user')
	}
}

fn (mut a InstagramAPI) profile_page(user_id string) !Value {
	variables := dict({
		'enable_integrity_filters': v(true)
		'id':                       v(user_id)
	})
	return a.call_graphql('PolarisProfilePageContentQuery', variables, notfound: 'user')!.at('user')!
}

fn (mut a InstagramAPI) user_by_web(username string) !Value {
	return a.extractor.cache('instagram._user_by_web_impl-${username}', fn [mut a, username] () !Value {
		return a.user_by_web_impl(username)!
	},
		exp: a.user_cache_exp
		mem: a.user_cache_mem
	)!
}

fn (mut a InstagramAPI) user_by_web_impl(username string) !Value {
	page := a.webpage('/' + username) or {
		if exception.is_a(err, .control) {
			return err
		}
		a.extractor.log.traceback(err)
		// Upstream means to raise a NotFoundError here, but logs the page first.
		return value.new_error('UnboundLocalError', "local variable 'page' referenced before assignment")
	}
	user_id := text.extr(page, '"profile_id":"', '"')
	if user_id != '' {
		return v({
			'id':       user_id
			'username': text.extr(page, '"params":{"username":"', '"')
		})
	}
	a.extractor.log.debug('Server response:\n${page}')
	return exception.not_found('user')
}

fn (mut a InstagramAPI) user(handle string, check_private bool) !Value {
	mut extr := a.extractor
	user_id := if handle.starts_with('id:') {
		handle[3..]
	} else {
		user := a.user_by_web(handle)!
		extr.assign_user(user)!
		user.at('id')!.str()
	}
	user := a.user_by_id(user_id)!

	if check_private && get(user, 'is_private')!.truthy() {
		status := user.get('friendship_status')
		if (status.truthy() && !status.get_or('following', true).truthy())
			|| !user.get_or('followed_by_viewer', true).truthy() {
			name := user.at('username')!.as_str('endswith')!
			s := if name.ends_with('s') { '' } else { 's' }
			extr.log.warning("${name}'${s} posts are private")
		}
	}

	extr.assign_user(user)!
	return user
}

fn (mut a InstagramAPI) user_collection(collection_id string) Posts {
	return a.pagination('/v1/feed/collection/${collection_id}/posts/', dict({
		'count': v(50)
	}),
		media: true
	)
}

fn (mut a InstagramAPI) user_feed(handle string) !Posts {
	variables := dict({
		'after':                  value.none_
		'before':                 value.none_
		'data':                   dict({
			'count':                             v(12)
			'include_reel_media_seen_timestamp': v(true)
			'include_relationship_info':         v(true)
			'latest_besties_reel_media':         v(true)
			'latest_reel_media':                 v(true)
		})
		'first':                  v(12)
		'include_multi_captions': v(true)
		'last':                   value.none_
		'username':               a.user(handle, true)!.at('username')!
	})
	variables.set('__relay_internal__pv__PolarisSEOIsCrawlerrelayprovider', false)

	return a.pagination_graphql('PolarisProfilePostsTabContentQuery_connection', variables,
		'xdt_api__v1__feed__user_timeline_graphql_connection', '')
}

fn (mut a InstagramAPI) user_reels(handle string) !Posts {
	user_id := v(a.user(handle, true)!.at('id')!.str())

	variables := dict({
		'after': value.none_
		'data':  dict({
			'include_feed_video': v(true)
			'page_size':          v(12)
			'target_user_id':     user_id
		})
		'first': v(12)
		'id':    user_id
	})

	return a.pagination_graphql('PolarisProfileReelsTabContentQuery_connection', variables,
		'fetch__XDTUserDict', '/reels')
}

fn (mut a InstagramAPI) user_reposts(handle string) !Posts {
	variables := dict({
		'max_id': value.none_
		'id':     v(a.user(handle, true)!.at('id')!.str())
	})

	return a.pagination_graphql('PolarisProfileRepostsTabContentRefetchQuery', variables,
		'fetch__XDTUserDict', '/reposts')
}

fn (mut a InstagramAPI) user_tagged(handle string) !Posts {
	variables := dict({
		'after':   value.none_
		'before':  value.none_
		'count':   v(12)
		'first':   v(12)
		'last':    value.none_
		'user_id': v(a.user(handle, true)!.at('id')!.str())
	})

	return a.pagination_graphql('PolarisProfileTaggedTabContentQuery_connection', variables,
		'xdt_api__v1__usertags__user_id__feed_connection', '/tagged')
}

fn (mut a InstagramAPI) user_followers(user_id Value) Posts {
	return a.pagination_following('/v1/friendships/${user_id}/followers/', dict({
		'count': v(12)
	}))
}

fn (mut a InstagramAPI) user_following(user_id Value) Posts {
	return a.pagination_following('/v1/friendships/${user_id}/following/', dict({
		'count': v(12)
	}))
}

fn (mut a InstagramAPI) user_saved() Posts {
	return a.pagination('/v1/feed/saved/posts/', dict({
		'count': v(50)
	}),
		media: true
	)
}

// page_data is the text of a page's element with the ID '__eqmc'. Without one, it is what the same
// calls of str.find() leave of the page, which is no JSON either.
fn page_data(page string) string {
	pos := page.index(' id="__eqmc"') or {
		return if page.ends_with('>') { '' } else { value.slice(page, 0, -1) }
	}
	start := page.index_after('>', pos) or { -1 }
	end := page.index_after('</script>', pos) or { return value.slice(page[start + 1..], 0, -1) }
	return if end > start { page[start + 1..end] } else { '' }
}

fn (mut a InstagramAPI) extract_fb_tokens(path string) !(string, string) {
	mut extr := a.extractor
	mut lsd := extr.config('lsd')
	mut dtsg := extr.config('fb-dtsg')
	if lsd.truthy() && dtsg.truthy() {
		extr.log.debug("Using 'config' GraphQL tokens")
		return lsd.str(), dtsg.str()
	}

	extr.log.debug('Extracting GraphQL tokens')
	page := a.webpage(path)!
	eqmc := util.json_loads(page_data(page))!
	if !lsd.truthy() {
		lsd = get(eqmc, 'l')!
		if !lsd.truthy() {
			lsd = v(text.extr(page, '"lsd":"', '"')).or_(v(text.extr(page, '"LSD",[],{"token":"',
				'"')))
		}
	}
	if !dtsg.truthy() {
		dtsg = get(eqmc, 'f')!.or_(v(text.extr(page, '"dtsg":{"token":"', '"')))
	}
	extr.log.debug("Found 'lsd=${lsd}' & 'fb_dtsg=${dtsg}'")
	return lsd.str(), dtsg.str()
}

// opname_info is the cached extract_opname_info().
fn (mut a InstagramAPI) opname_info(opname string, path string) !Value {
	return a.extractor.cache('instagram._extract_opname_info-${opname}', fn [mut a, opname, path] () !Value {
		return a.extract_opname_info(opname, path)!
	},
		exp: 86400
		mem: false
	)!
}

const opnames = queries.keys().join('|')

const docids_pattern = re.re(r'__d\("(' + opnames +
	r')_instagramRelayOperation",\[\],\(function\([^)]+\).+?\bexports="([^"]+)')

const params_pattern = re.re(r'__d\("(' + opnames + r')(?:\.graphql|\$Parameters)",\[([^\]]+)\]')

const scripts_root = 'https://static.cdninstagram.com/rsrc.php/'

// extract_opname_info finds the ID of a query and the names of its parameters in the scripts of a page.
fn (mut a InstagramAPI) extract_opname_info(opname string, path string) !Value {
	mut extr := a.extractor
	extr.log.debug('Collecting GraphQL parameters')

	mut docids := map[string]string{}
	mut params := map[string][]string{}

	page := a.webpage(path)!
	for href in util.unique(text.extract_iter(page, 'href="' + scripts_root, '"')) {
		if !href.ends_with('.js') {
			continue
		}
		url := scripts_root + text.unescape(href)
		script := extr.request(url, interval: false)!.text()
		for m in docids_pattern.finditer(script) {
			docids[m.group(1)] = m.group(2)
		}
		for m in params_pattern.finditer(script) {
			if params[m.group(1)].len == 0 {
				mut names := []string{}
				for param in m.group(2).split(',') {
					if param.ends_with('.relayprovider"') {
						names << value.slice(param, 1, -15)
					}
				}
				params[m.group(1)] = names
			}
		}
	}

	mut infos := map[string]Value{}
	for name, docid in docids {
		info := value.tuple([v(docid), if names := params[name] { v(names) } else { value.none_ }])
		infos[name] = info
		extr.cache_update('instagram._extract_opname_info-${name}', info, exp: 86400)
	}

	// Upstream has IDs of its own, but does not get to use them.
	return infos[opname] or { return value.new_error('KeyError', "'${opname}'") }
}

// webpage is the cached _webpage().
fn (mut a InstagramAPI) webpage(path string) !string {
	return a.extractor.cache('instagram._webpage-${path}', fn [mut a, path] () !Value {
		headers := {
			'Accept':         'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8,application/signed-exchange;v=b3;q=0.7'
			'Sec-Fetch-Site': 'none'
			'Sec-Fetch-Mode': 'navigate'
			'Sec-Fetch-User': '?1'
			'Sec-Fetch-Dest': 'document'
		}
		mut extr := a.extractor
		response := extr.request('${extr.root}${path}/', headers: headers, interval: false)!
		return v(response.text())
	})!.str()
}

// prepare_graphql makes the headers and the form of a query. `fieldname` can be ''.
fn (mut a InstagramAPI) prepare_graphql(opname string, variables Value, fieldname string, subpath string) !(map[string]string, Value) {
	mut extr := a.extractor
	root := extr.root

	mut path := subpath
	if extr.user.truthy() {
		path = '/${extr.user.at('username')!}${path}'
	} else if path != '' {
		path = '/instagram' + path
	}

	fb_lsd, fb_dtsg := a.extract_fb_tokens(path)!
	info := a.opname_info(opname, path)!
	docid := info.idx(0)!
	params := info.idx(1)!
	if params.truthy() {
		for param in params.iter()! {
			variables.setdefault('__relay_internal__pv__${param}relayprovider',
				param != v('PolarisSEOIsCrawler'))
		}
	}

	mut headers := {
		'Accept':                '*/*'
		'Content-Type':          'application/x-www-form-urlencoded'
		'X-FB-Friendly-Name':    opname
		'X-CSRFToken':           extr.csrf_token
		'X-IG-App-ID':           '936619743392459'
		'X-IG-Max-Touch-Points': '0'
		'X-FB-LSD':              fb_lsd
		'X-ASBD-ID':             '359341'
		'Origin':                root
		'Alt-Used':              value.slice(root, 8)
		'Connection':            'keep-alive'
		'Referer':               '${root}${path}/'
		'Sec-Fetch-Dest':        'empty'
		'Sec-Fetch-Mode':        'cors'
		'Sec-Fetch-Site':        'same-site'
	}
	if fieldname != '' {
		headers['X-Root-Field-Name'] = fieldname
	}
	body := dict({
		'av':                       v('17841415137994167')
		'__d':                      v('www')
		'__user':                   v('0')
		'__a':                      v('1')
		'__req':                    v('0')
		'__hs':                     v('20731.HYP%3Ainstagram_web_pkg.2.1...0')
		'dpr':                      v('1')
		'__ccg':                    v('EXCELLENT')
		'__rev':                    v('1049285836')
		'__hsi':                    v('7693193318680449885')
		'__comet_req':              v('7')
		'fb_dtsg':                  v(fb_dtsg)
		'jazoest':                  v('26461')
		'lsd':                      v(fb_lsd)
		'fb_api_caller_class':      v('RelayModern')
		'fb_api_req_friendly_name': v(opname)
		'server_timestamps':        v('true')
		'variables':                v(util.json_dumps(variables))
		'doc_id':                   docid.or_(v(queries[opname]))
	})

	return headers, body
}

// load_graphql is the 'data' of a response, or the field of it that is called `fieldname`.
fn (mut a InstagramAPI) load_graphql(response string, fieldname string) !Value {
	// remove 'for (;;);' guard
	result := response[response.index('{') or { 0 }..]

	mut msg := ''
	if data := util.json_loads(result) {
		if res := graphql_data(data, fieldname) {
			return res
		}
		errors := get(data, 'errors')!
		description := data.get('errorDescription')
		msg = if errors.truthy() {
			'"${errors.idx(0)!.at('message')!}"'
		} else if description.truthy() {
			'"${data.get('errorSummary')} - ${description}"'
		} else {
			'Failed to load API data'
		}
	} else {
		msg = 'Failed to load API data (${exception.name(err)}: ${err.msg()})'
	}

	a.extractor.log.debug('Server response:\n${result}')
	return exception.abort(msg)
}

fn graphql_data(data Value, fieldname string) !Value {
	res := data.at('data')!
	return if fieldname == '' { res } else { res.at(fieldname)! }
}

fn (mut a InstagramAPI) call(endpoint string, args RequestArgs) !Value {
	mut extr := a.extractor

	return extr.request_json('https://www.instagram.com/api' + endpoint, RequestArgs{
		...args
		headers: {
			'Accept':                '*/*'
			'X-CSRFToken':           extr.csrf_token
			'X-IG-App-ID':           '936619743392459'
			'X-ASBD-ID':             '359341'
			'X-IG-WWW-Claim':        extr.www_claim
			'X-IG-Max-Touch-Points': '0'
			'X-Requested-With':      'XMLHttpRequest'
		}
	})!
}

fn (mut a InstagramAPI) call_graphql(opname string, variables Value, args RequestArgs) !Value {
	mut extr := a.extractor

	headers, body := a.prepare_graphql(opname, variables, '', '')!

	extr.log.debug('${opname} (${body.at('doc_id')!})')
	extr.log.debug(body.at('variables')!.str())
	response := extr.request(extr.root + '/api/graphql', RequestArgs{
		...args
		method:  'POST'
		headers: headers
		data:    body
	})!
	return a.load_graphql(response.text(), '')!
}

@[params]
struct PaginationArgs {
	media  bool // whether the posts are in the 'media' of the items
	cursor bool = true
}

fn (mut a InstagramAPI) pagination(endpoint string, params Value, o PaginationArgs) Posts {
	return fn [mut a, endpoint, params, o] (emit Emit) ! {
		mut extr := a.extractor
		if o.cursor {
			params.set('max_id', extr.init_cursor())
		}

		for {
			data := a.call(endpoint, params: params)!

			for item in data.at('items')!.iter()! {
				if o.media {
					emit(item.at('media')!)!
				} else {
					emit(item)!
				}
			}

			if !data.get('more_available').truthy() {
				if o.cursor {
					extr.update_cursor(value.none_)
				}
				return
			}
			next_max_id := data.at('next_max_id')!
			params.set('max_id', if o.cursor {
				extr.update_cursor(next_max_id)
			} else {
				next_max_id
			})
		}
	}
}

fn (mut a InstagramAPI) pagination_sections(endpoint string, params Value) Posts {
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

fn (mut a InstagramAPI) pagination_following(endpoint string, params Value) Posts {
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

fn (mut a InstagramAPI) pagination_graphql(opname string, variables Value, fieldname string, path string) Posts {
	return fn [mut a, opname, variables, fieldname, path] (emit Emit) ! {
		mut extr := a.extractor
		url := extr.root + '/graphql/query'

		reposts := variables.has('max_id')
		cursor := if reposts { 'max_id' } else { 'after' }
		variables.set(cursor, extr.init_cursor())
		mut headers, body := a.prepare_graphql(opname, variables, fieldname, path)!

		for {
			extr.log.debug('${opname} (${body.at('doc_id')!})')
			extr.log.debug(body.at('variables')!.str())
			headers['X-CSRFToken'] = extr.csrf_token
			response := extr.request(url, method: 'POST', headers: headers.clone(), data: body)!
			mut data := a.load_graphql(response.text(), fieldname)!

			if reposts {
				data = data.at('user_reposts_timeline')!

				for item in data.at('repost_grid_items')!.iter()! {
					emit(item.at('media')!)!
				}

				if !data.get('repost_more_available').truthy() {
					break
				}
				variables.set(cursor, extr.update_cursor(data.at('repost_next_max_id')!))
			} else {
				if data.is_none() {
					return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
				}
				if !data.has('edges') {
					mut found := false
					for val in data.values() {
						if val.is_dict() && val.has('edges') {
							data = val
							found = true
							break
						}
					}
					if !found {
						break
					}
				}

				for edge in data.at('edges')!.iter()! {
					emit(edge.at('node')!)!
				}

				info := data.get('page_info')
				if !info.truthy() || !info.get('has_next_page').truthy() {
					break
				}
				variables.set(cursor, extr.update_cursor(info.at('end_cursor')!))
			}

			body.set('variables', util.json_dumps(variables))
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
