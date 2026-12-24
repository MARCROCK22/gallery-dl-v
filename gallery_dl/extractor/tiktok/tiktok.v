// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.tiktok.com/
module tiktok

import crypto.sha256
import math
import gallery_dl.config
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.python
import gallery_dl.random
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, v }
import gallery_dl.ytdl

const base_pattern = r'(?:https?://)?(?:www\.)?tiktokv?\.com'

// site is what the classes have in common.
const site = Class{
	category:       'tiktok'
	directory_fmt:  ['{category}', '{user}']
	filename_fmt:   '{id}{num:?_//>02} {title[b:150]}{file_id:? [/]/}.{extension}'
	archive_fmt:    '{id}_{num}_{file_id}'
	root:           'https://www.tiktok.com'
	cookies_domain: '.tiktok.com'
}

pub const classes = [
	Class{
		...site
		name:        'TiktokPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(?:@([\w_.-]*)|share)/(?:phot|vide)o/(\d+)'
		example:     'https://www.tiktok.com/@USER/photo/1234567890'
		new:         fn () Site {
			return &TiktokPost{}
		}
	},
	Class{
		...site
		name:        'TiktokVmpostExtractor'
		subcategory: 'vmpost'
		pattern:     r'(?:https?://)?(?:(?:v[mt]\.)?tiktok\.com|(?:www\.)?tiktok\.com/t)/(?!@)([^/?#]+)'
		example:     'https://vm.tiktok.com/1a2B3c4E5'
		new:         fn () Site {
			return &TiktokVmpost{}
		}
	},
	Class{
		...site
		name:           'TiktokUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + r'/@([\w_.-]+)/?(?:$|\?|#)'
		example:        'https://www.tiktok.com/@USER'
		new:            fn () Site {
			return &TiktokUser{}
		}
	},
	Class{
		...site
		name:        'TiktokAvatarExtractor'
		subcategory: 'avatar'
		pattern:     base_pattern + r'/@([\w_.-]+)/avatar'
		example:     'https://www.tiktok.com/@USER/avatar'
		new:         fn () Site {
			return &TiktokAvatar{}
		}
	},
	Class{
		...site
		name:        'TiktokPostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + r'/@([\w_.-]+)/posts'
		example:     'https://www.tiktok.com/@USER/posts'
		new:         fn () Site {
			return &TiktokPosts{}
		}
	},
	Class{
		...site
		name:        'TiktokRepostsExtractor'
		subcategory: 'reposts'
		pattern:     base_pattern + r'/@([\w_.-]+)/reposts'
		example:     'https://www.tiktok.com/@USER/reposts'
		new:         fn () Site {
			return &TiktokReposts{}
		}
	},
	Class{
		...site
		name:        'TiktokStoriesExtractor'
		subcategory: 'stories'
		pattern:     base_pattern + r'/@([\w_.-]+)/stories'
		example:     'https://www.tiktok.com/@USER/stories'
		new:         fn () Site {
			return &TiktokStories{}
		}
	},
	Class{
		...site
		name:        'TiktokLikesExtractor'
		subcategory: 'likes'
		pattern:     base_pattern + r'/@([\w_.-]+)/like[sd]'
		example:     'https://www.tiktok.com/@USER/liked'
		new:         fn () Site {
			return &TiktokLikes{}
		}
	},
	Class{
		...site
		name:        'TiktokSavedExtractor'
		subcategory: 'saved'
		pattern:     base_pattern + r'/@([\w_.-]+)/saved'
		example:     'https://www.tiktok.com/@USER/saved'
		new:         fn () Site {
			return &TiktokSaved{}
		}
	},
	Class{
		...site
		name:        'TiktokFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/following'
		example:     'https://www.tiktok.com/following'
		new:         fn () Site {
			return &TiktokFollowing{}
		}
	},
]

// source is the part that runs in Python.
const source = $embed_file('tiktok.py').to_string()

// Shared is what upstream keeps in the class TiktokExtractor itself.
@[heap]
struct Shared {
mut:
	// rehydration_data_cache has the user details of the profiles that have been requested.
	rehydration_data_cache map[string]Value
}

const shared_ = &Shared{}

// Tiktok is the base of the tiktok extractors.
struct Tiktok {
	extractor.Extractor
mut:
	photo           Value
	audio           Value
	video           Value
	cover           Value
	subtitles       Value
	range           Value
	range_predicate []util.Range
	// If one of these fields is none, the filter for it is disabled.
	// Therefore, if both fields are none, all subtitles are extracted.
	subtitle_sources ?[]string
	subtitle_langs   ?[]string

	rehydration_data_app_context_cache Value

	tiktok_url string // of the current post
	ended      bool   // the job does not want any more messages
}

// PostSite is a site whose items() is post_items().
interface PostSite {
	Site
mut:
	tiktok() &Tiktok
	posts() ![]string
}

fn (mut x Tiktok) tiktok() &Tiktok {
	return unsafe { &x }
}

fn (mut x Tiktok) init() ! {
	x.photo = x.config('photos', v(true))
	x.audio = x.config('audio', v(true))
	x.video = x.config('videos', v(true))
	x.cover = x.config('covers', v(false))
	x.subtitles = x.config('subtitles', v(false))

	x.range = x.config('tiktok-range').or_(v(''))
	x.range_predicate = util.predicate_range_parse(x.range)!

	if x.subtitles.truthy() && x.subtitles != v('all') {
		if !x.subtitles.is_str() {
			x.subtitles = v('ASR')
		}

		known_sources := ['ASR', 'MT', 'LC']
		filters := x.subtitles.s.split(',')
		sources := known_sources.filter(it in filters)
		if sources.len > 0 {
			x.subtitle_sources = sources
		}
		langs := filters.filter(it !in known_sources)
		if langs.len > 0 {
			x.subtitle_langs = langs
		}
	}
}

// post_items is TiktokExtractor.items().
fn post_items(mut s PostSite) ! {
	mut x := s.tiktok()
	for tiktok_url in s.posts()! {
		x.tiktok_url = tiktok_url
		x.extract_post() or {
			if x.ended {
				return err
			}
			x.log.traceback(err)
			x.log.error('${x.tiktok_url}: Failed to extract post (${exception.name(err)}: ${err.msg()})')
		}
	}
}

// send_directory and send_url tell the errors of the job from those of a post.
fn (mut x Tiktok) send_directory(post Value) ! {
	x.yield_directory(post) or {
		x.ended = true
		return err
	}
}

fn (mut x Tiktok) send_url(url string, post Value) ! {
	x.yield_url(url, post) or {
		x.ended = true
		return err
	}
}

// extract_post sends the messages of the post at tiktok_url.
fn (mut x Tiktok) extract_post() ! {
	x.tiktok_url = sanitize_url(x.tiktok_url)

	mut data := x.extract_rehydration_data(x.tiktok_url)!
	if !expr.contains(data, v('webapp.video-detail'))! {
		// Only /video/ links result in the video-detail dict we
		// need. Try again using that form of link.
		x.tiktok_url = sanitize_url(data.at('seo.abtest', 'canonical')!.as_str('replace')!)
		data = x.extract_rehydration_data(x.tiktok_url)!
	}
	video_detail := data.at('webapp.video-detail')!
	if !x.check_status_code(video_detail, x.tiktok_url, 'post')! {
		return
	}
	post := video_detail.at('itemInfo', 'itemStruct')!

	author := get(post, 'author')!
	post.set('user', if author.truthy() { author.at('uniqueId')!.or_(v('')) } else { v('') })
	post.set('date', dt.parse_ts(post.at('createTime')!))
	post.set('post_type', if post.has('imagePost') { 'image' } else { 'video' })
	original_title := post.at('desc')!
	mut title := original_title

	x.send_directory(post)!
	mut ytdl_media := ''

	if post.has('imagePost') {
		if x.photo.truthy() {
			if !original_title.truthy() {
				title = v('TikTok photo #${post.at('id')!}')
			}
			img_list := post.at('imagePost', 'images')!
			for i, img in img_list.iter()! {
				url := img.at('imageURL', 'urlList')!.idx(0)!
				nameext_from_url(url, post)
				post.update(dict({
					'type':    v('image')
					'image':   img
					'title':   title
					'num':     v(i + 1)
					'file_id': v(post.get('filename').s.all_before('~'))
					'width':   img.at('imageWidth')!
					'height':  img.at('imageHeight')!
				}))
				x.send_url(url.str(), post)!
			}
		}

		if x.audio.truthy() && post.has('music') {
			if x.audio == v('ytdl') {
				ytdl_media = 'audio'
			} else {
				url := x.extract_audio(post)!
				if url.truthy() {
					x.send_url(url.str(), post)!
				}
			}
		}
	} else if post.has('video') {
		if x.video == v('ytdl') {
			ytdl_media = 'video'
		} else if x.video.truthy() {
			url := x.extract_video(post)!
			if url.truthy() {
				x.send_url(url.str(), post)!
				post.delete('_fallback')
			}
		}

		if x.cover.truthy() {
			x.extract_covers(post, 'video', fn [mut x, post] (url Value) ! {
				x.send_url(url.str(), post)!
				if x.cover != v('all') {
					return value.stop_iteration()
				}
			}) or { value.stopped(err)! }
		}

		if x.subtitles.truthy() {
			x.extract_subtitles(post, 'video', fn [mut x, post] (url Value) ! {
				x.send_url(url.str(), post)!
			})!

			// remove the subtitle related fields for the next item
			post.delete('subtitle_lang_id')
			post.delete('subtitle_lang_codename')
			post.delete('subtitle_format')
			post.delete('subtitle_version')
			post.delete('subtitle_source')
		}
	} else {
		x.log.info('${x.tiktok_url}: Skipping post')
	}

	if ytdl_media != '' {
		if !original_title.truthy() {
			title = v('TikTok ${ytdl_media} #${post.at('id')!}')
		}
		post.update(dict({
			'type':      v(ytdl_media)
			'image':     value.none_
			'filename':  v('')
			'extension': v(if ytdl_media == 'audio' { 'mp3' } else { 'mp4' })
			'title':     title
			'num':       v(0)
			'file_id':   v('')
			'width':     v(0)
			'height':    v(0)
		}))
		x.send_url('ytdl:' + x.tiktok_url, post)!
	}
}

fn sanitize_url(url string) string {
	return text.ensure_http_scheme(url.replace_once('/photo/', '/video/'))
}

// nameext_from_url is text.nameext_from_url() for a URL that can be None.
fn nameext_from_url(url Value, post Value) {
	text.nameext_from_url(if url.is_str() { url.s } else { '' }, post)
}

// get is Python's x.get(key, default) for a value that can be something else than a dict: the user sees
// the errors of a post.
fn get(x Value, key string, default ...Value) !Value {
	if !x.is_dict() {
		return value.new_error('AttributeError', "'${x.type_name()}' object has no attribute 'get'")
	}
	return if x.has(key) { x.get(key) } else { default[0] or { value.none_ } }
}

@[params]
struct RehydrationArgs {
	additional_keys []string
	has_keys        []string
}

fn (mut x Tiktok) extract_rehydration_data(url string, a RehydrationArgs) !Value {
	mut tries := i64(0)
	mut challenge_attempt := false
	for {
		mut response := x.request(url, headers: generate_headers())!
		if response.history.len > 0 && response.url.contains('/login') {
			return exception.authorization("HTTP redirect to login page ('${response.url.all_before('?')}')")
		}
		html := response.text()
		data := rehydration_data(html, a) or {
			failure := err
			if exception.name(failure) !in ['JSONDecodeError', 'ValueError', 'KeyError'] {
				return failure
			}
			// Even if the retries option has been set to 0, we should
			// always at least try to solve the JS challenge and go again
			// immediately.
			if !challenge_attempt {
				challenge_attempt = true
				x.log.info('Solving JavaScript challenge')
				mut solved := true
				x.solve_challenge(html) or {
					solved = false
					x.log.traceback(err)
					x.log.warning('${url.all_after_last('/')}: Failed to solve JavaScript challenge. If you ' +
						'keep encountering this issue, please try again with the --write-pages option ' +
						'and include the resulting page in your bug report')
				}
				if solved {
					continue
				}
			}

			// We've already tried resolving the challenge, and either
			// resolving it failed, or resolving it didn't get us the
			// rehydration data, so fail this attempt.
			x.log.warning('${url.all_after_last('/')}: Failed to retrieve rehydration data (${tries + 1}/${if x.retries == max_i64 {
				'inf'
			} else {
				x.retries.str()
			}})')
			if tries >= x.retries {
				return failure
			}
			tries++
			x.sleep(x.timeout.to_f64()!, 'retry')
			challenge_attempt = false
			continue
		}
		return data
	}
	return value.none_
}

fn rehydration_data(html string, a RehydrationArgs) !Value {
	mut data := util.json_loads(text.extr(html,
		'<script id="__UNIVERSAL_DATA_FOR_REHYDRATION__" type="application/json">', '</script>'))!
	data = data.at('__DEFAULT_SCOPE__')!
	for key in a.additional_keys {
		data = data.at(key)!
	}
	for assert_key in a.has_keys {
		if !expr.contains(data, v(assert_key))! {
			return value.new_error('KeyError', value.str_repr(assert_key))
		}
	}
	return data
}

fn (mut x Tiktok) extract_rehydration_data_user(profile_url string, additional_keys ...string) !Value {
	mut state := unsafe { shared_ }
	mut data := value.none_
	if known := state.rehydration_data_cache[profile_url] {
		data = known
	} else {
		data = x.extract_rehydration_data(profile_url,
			has_keys: ['webapp.user-detail', 'webapp.app-context']
		)!
		state.rehydration_data_cache[profile_url] = data.at('webapp.user-detail')!
		x.rehydration_data_app_context_cache = data.at('webapp.app-context')!
		data = data.at('webapp.user-detail')!
	}
	if !x.check_status_code(data, profile_url, 'profile')! {
		return exception.extraction('${profile_url}: could not extract rehydration data')
	}
	return data.at(...additional_keys) or {
		if value.error_name(err) != 'KeyError' {
			return err
		}
		x.log.traceback(err)
		// upstream wants to raise an ExtractionError with the format string '%s: could not extract
		// rehydration data (%s)' and its values, which that class does not take
		return value.new_error('TypeError', 'GalleryDLException.__init__() takes from 1 to 3 positional arguments but 4 were given')
	}
}

fn (mut x Tiktok) ensure_rehydration_data_app_context_cache_is_populated() ! {
	if !x.rehydration_data_app_context_cache.truthy() {
		x.rehydration_data_app_context_cache = x.extract_rehydration_data('https://www.tiktok.com/',
			additional_keys: ['webapp.app-context']
		)!
	}
}

fn (mut x Tiktok) solve_challenge(html string) ! {
	cs := text.extr(text.extr(html, 'id="cs"', '>'), 'class="', '"')
	c := util.json_loads(util.b64decode(cs)!)!

	// find index of expected digest
	expected := util.b64rdecode(c.at('v', 'c')!.to_str()! + '==')!
	mut base := sha256.new()
	base.write(util.b64rdecode(c.at('v', 'a')!.to_str()! + '==')!)!
	mut test := sha256.new()
	mut digest := []u8{len: sha256.size}
	mut idx := 0
	for idx < 1_000_000 {
		test.copy_from(base)
		test.write(idx.str().bytes())!
		test.checksum_into(mut digest)
		if digest == expected {
			break
		}
		idx++
	}
	if idx == 1_000_000 {
		return exception.extraction('failed to find matching digest')
	}

	// extract cookie names
	wci := text.extr(text.extr(html, 'id="wci"', '>'), 'class="', '"')
	rci := text.extr(text.extr(html, 'id="rci"', '>'), 'class="', '"')
	rs := text.extr(text.extr(html, 'id="rs"', '>'), 'class="', '"')

	// set cookie values
	domain := x.cookies_domain
	expires := i64(dt.time()) + 5
	c.set('d', util.b64rencode(idx.str().bytes()))
	x.cookies.set_cookie(http.new_cookie(wci, util.b64rencode(util.json_dumps(c).bytes()),
		domain:  domain
		expires: expires
	))
	if rs != '' {
		x.cookies.set_cookie(http.new_cookie(rci, rs, domain: domain, expires: expires))
	}
}

fn (mut x Tiktok) extract_sec_uid(profile_url string, user_name string) !string {
	sec_uid := x.extract_id(profile_url, user_name, r'MS4wLjABAAAA[\w-]{32,64}', 'secUid')!
	if sec_uid == '' {
		return exception.abort('${user_name}: unable to extract secondary user ID')
	}
	return sec_uid
}

fn (mut x Tiktok) extract_author_id(profile_url string, user_name string) !string {
	author_id := x.extract_id(profile_url, user_name, r'[0-9]+', 'id')!
	if author_id == '' {
		return exception.abort('${user_name}: unable to extract user ID')
	}
	return author_id
}

// extract_id returns '' for upstream's None.
fn (mut x Tiktok) extract_id(profile_url string, user_name string, regex string, id_key string) !string {
	pattern := re.re(regex)

	if _ := pattern.fullmatch(user_name) {
		// If it was provided in the URL, then we can skip extracting it
		// from the rehydration data.
		return user_name
	}

	id := x.extract_rehydration_data_user(profile_url, 'userInfo', 'user', id_key)!
	if !id.is_str() {
		return value.new_error('TypeError', "expected string or bytes-like object, got '${id.type_name()}'")
	}
	return if _ := pattern.fullmatch(id.s) { id.s } else { '' }
}

fn (mut x Tiktok) extract_video(post Value) !Value {
	video := post.at('video')!
	urls := extract_video_urls(video)!
	if urls.len == 0 {
		return exception.extraction('${post.at('id')!}: Failed to extract video URLs. You may need cookies to continue.')
	}

	url := urls[0]
	nameext_from_url(url, post)
	post.update(dict({
		'_fallback': value.list(urls[1..].clone())
		'type':      v('video')
		'image':     value.none_
		'title':     post.at('desc')!.or_(v('TikTok video #${post.at('id')!}'))
		'duration':  video.get('duration')
		'num':       v(0)
		'file_id':   v('')
		'width':     video.get('width')
		'height':    video.get('height')
	}))
	if !post.get('extension').truthy() {
		post.set('extension', video.get_or('format', 'mp4'))
	}
	return url
}

fn extract_video_urls(video Value) ![]Value {
	mut urls := []Value{}

	// First, look for bitrateInfo.
	// This will include URLs pointing to the best quality videos.
	if expr.contains(video, v('bitrateInfo'))! {
		mut bitrate_info := video.get('bitrateInfo')
		if !bitrate_info.is_list() {
			bitrate_info = v([bitrate_info])
		}
		mut bitrate_urls := map[i64][]Value{}
		for video_info in bitrate_info.arr() {
			if text.lower(get(video_info, 'Format', v(''))!.as_str('lower')!) == 'dash' {
				continue
			}
			play_addr := video_info.at('PlayAddr')!
			width := text.parse_int(get(play_addr, 'Width')!)
			height := text.parse_int(play_addr.get('Height'))
			size := width * height
			list := play_addr.get('UrlList')
			if known := bitrate_urls[size] {
				mut all := known.clone()
				all << list.iter()!
				bitrate_urls[size] = all
			} else {
				if !list.is_list() {
					return value.new_error('AttributeError', "'${list.type_name()}' object has no attribute 'copy'")
				}
				bitrate_urls[size] = list.arr().clone()
			}
		}
		// Sort the URLs by descending quality.
		mut sizes := bitrate_urls.keys()
		sizes.sort(a > b)
		for size in sizes {
			urls << bitrate_urls[size] or { continue }
		}
	}

	// As a fallback, try to look for the root playAddr,
	// which won't necessarily point to the best quality.
	if video.has('playAddr') {
		urls << video.get('playAddr')
	}

	return urls
}

fn (mut x Tiktok) extract_audio(post Value) !Value {
	audio := post.at('music')!
	url := audio.at('playUrl')!
	nameext_from_url(url, post)
	post.update(dict({
		'type':     v('audio')
		'image':    value.none_
		'title':    post.at('desc')!.or_(v('TikTok audio #${post.at('id')!}'))
		'duration': audio.get('duration')
		'num':      v(0)
		'file_id':  audio.get('id')
		'width':    v(0)
		'height':   v(0)
	}))
	if !post.get('extension').truthy() {
		post.set('extension', 'mp3')
	}
	return url
}

fn (mut x Tiktok) extract_covers(post Value, type_ string, emit Emit) ! {
	media := post.at(type_)!

	for cover_id in ['thumbnail', 'cover', 'originCover', 'dynamicCover'] {
		url := get(media, cover_id)!
		if url.truthy() {
			nameext_from_url(url, post)
			post.update(dict({
				'type':      v('cover')
				'extension': v('jpg')
				'image':     url
				'title':     post.at('desc')!.or_(v('TikTok ${type_} cover #${post.at('id')!}'))
				'duration':  media.get('duration')
				'num':       v(0)
				'file_id':   v(cover_id)
				'width':     v(0)
				'height':    v(0)
			}))
			emit(url)!
		}
	}
}

fn (mut x Tiktok) extract_subtitles(post Value, type_ string, emit Emit) ! {
	media := post.at(type_)!
	sources_filtered := x.subtitle_sources != none
	langs_filtered := x.subtitle_langs != none
	sources := x.subtitle_sources or { []string{} }
	langs := x.subtitle_langs or { []string{} }

	for subtitle in get(media, 'subtitleInfos', value.new_list())!.iter()! {
		sub_lang_id := get(subtitle, 'LanguageID')!
		sub_lang_codename := subtitle.get('LanguageCodeName')
		sub_format := subtitle.get('Format')
		sub_version := subtitle.get('Version')
		sub_source := subtitle.get('Source')

		sources_match := sub_source.is_str() && sub_source.s in sources
		langs_match := sub_lang_codename.is_str() && sub_lang_codename.s in langs

		// Subtitles will be extracted when either filter matches.
		if !sources_match && !langs_match && (sources_filtered || langs_filtered) {
			continue
		}

		url := subtitle.get('Url')
		if url.truthy() {
			nameext_from_url(url, post)

			// subtitle urls may not specify a filename,
			// so the metadata can be used to build one.
			if !post.get('filename').truthy() {
				post.set('filename', '${post.at('id')!}_${sub_lang_codename}_${sub_version}_${sub_source}')
				post.set('extension', text.lower(sub_format.as_str('lower')!))

				// replace extensions for known formats
				if post.get('extension') == v('webvtt') {
					post.set('extension', 'vtt')
				} else if post.get('extension') == v('creator_caption') {
					post.set('extension', 'json')
				}
			}

			post.update(dict({
				'type':                   v('subtitle')
				'image':                  value.none_
				'title':                  post.at('desc')!.or_(v('TikTok ${type_} subtitle #${post.at('id')!}'))
				'duration':               media.get('duration')
				'num':                    v(0)
				'file_id':                v('${sub_lang_id}_${sub_lang_codename}_${sub_source}_${sub_version}_${sub_format}')
				'subtitle_lang_id':       sub_lang_id
				'subtitle_lang_codename': sub_lang_codename
				'subtitle_format':        sub_format
				'subtitle_version':       sub_version
				'subtitle_source':        sub_source
				'width':                  v(0)
				'height':                 v(0)
			}))
			emit(url)!
		}
	}
}

fn (mut x Tiktok) check_status_code(detail Value, url string, type_of_url string) !bool {
	status := get(detail, 'statusCode')!
	if !status.truthy() {
		return true
	}

	if status == v(10222) {
		// Video count workaround ported from yt-dlp: sometimes TikTok
		// reports a profile as private even though we have the cookies to
		// access it. We know that we can access it if we can see the
		// videos stats. If we can't, we assume that we don't have access
		// to the profile.
		// We only care about this workaround for webapp.user-detail
		// objects, so always fail the workaround for e.g.
		// webapp.video-detail objects.
		count := extract_video_count_from_user_detail(detail)!
		if count.is_none() {
			x.log.error('${url}: Login required to access this ${type_of_url}')
		} else if count.int() > 0 {
			return true
		} else {
			x.log.error('${url}: Login required to access this ${type_of_url}, or this profile has no videos posted')
		}
	} else if status == v(10221) {
		x.log.error('${url}: User account could not be found')
	} else if status == v(10204) {
		x.log.error('${url}: Requested ${type_of_url} not available')
	} else if status == v(10231) {
		x.log.error('${url}: Region locked - Try downloading with a VPN/proxy connection')
	} else {
		x.log.error("${url}: Received unknown error code ${status} ('${detail.get('statusMsg').or_(v(''))}')")
	}
	return false
}

// extract_video_count_from_user_detail returns an int or None.
fn extract_video_count_from_user_detail(detail Value) !Value {
	user_info := detail.get('userInfo')
	if !user_info.truthy() {
		return value.none_
	}
	stats := user_info.get('stats').or_(user_info.get('statsV2'))
	// stats.videoCount is an int, but statsV2.videoCount is a
	// string, so we must explicitly convert the attribute.
	return video_count(stats) or {
		if value.error_name(err) in ['KeyError', 'ValueError'] {
			return value.none_
		}
		return err
	}
}

fn video_count(stats Value) !Value {
	return stats.at('videoCount')!.to_int()!
}

// TiktokPost extracts a single video or photo TikTok link.
struct TiktokPost {
	Tiktok
}

fn (mut x TiktokPost) items() ! {
	post_items(mut x)!
}

fn (mut x TiktokPost) posts() ![]string {
	user, post_id := x.group(0), x.group(1)
	return ['${x.root}/@${user}/video/${post_id}']
}

// TiktokVmpost extracts a single video or photo TikTok VM link.
struct TiktokVmpost {
	Tiktok
}

fn (mut x TiktokVmpost) items() ! {
	url := x.request_location(text.ensure_http_scheme(x.url),
		headers:  {
			'User-Agent': 'facebookexternalhit/1.1'
		}
		notfound: 'post'
	)!
	if url.len_utf8() <= 28 {
		// https://www.tiktok.com/?_r=1
		return exception.not_found('post')
	}

	x.yield_queue(url.all_before('?'), dict({
		'_extractor': v('TiktokPostExtractor')
	}))!
}

// TiktokUser is the extractor for a TikTok user profile.
struct TiktokUser {
	Tiktok
}

fn (mut x TiktokUser) items() ! {
	base := '${x.root}/@${x.group(0)}/'
	x.dispatch_extractors([
		['TiktokAvatarExtractor', base + 'avatar'],
		['TiktokPostsExtractor', base + 'posts'],
		['TiktokRepostsExtractor', base + 'reposts'],
		['TiktokStoriesExtractor', base + 'stories'],
		['TiktokLikesExtractor', base + 'likes'],
		['TiktokSavedExtractor', base + 'saved'],
	], default: ['avatar', 'posts'])!
}

struct TiktokAvatar {
	Tiktok
}

fn (mut x TiktokAvatar) items() ! {
	user_name := x.group(0)
	profile_url := '${x.root}/@${user_name}'

	data := x.extract_rehydration_data_user(profile_url, 'userInfo', 'user')!
	data.set('user', data.get_or('uniqueId', user_name))
	mut avatar_url := data.get('avatarLarger').or_(data.get('avatarMedium'))
	if !avatar_url.truthy() {
		avatar_url = data.at('avatarThumb')!
	}
	avatar := data.copy()
	nameext_from_url(avatar_url, avatar)
	avatar.update(dict({
		'type':    v('avatar')
		'title':   v('@' + data.get('user').to_str()!)
		'id':      data.at('id')!
		'file_id': v(avatar.get('filename').s.all_before('~'))
		'num':     v(0)
	}))

	x.yield_directory(avatar)!
	x.yield_url(avatar_url.str(), avatar)!
}

struct TiktokPosts {
	Tiktok
mut:
	user_provided_cookies bool
	post_order            string
}

fn (mut x TiktokPosts) items() ! {
	post_items(mut x)!
}

fn (mut x TiktokPosts) posts() ![]string {
	user_name := x.group(0)
	profile_url := '${x.root}/@${user_name}'
	x.user_provided_cookies = x.cookies.len() > 0

	// If set to "ytdl", we shall first go via yt-dlp. If that fails,
	// we shall attempt to extract directly.
	mut ytdl_ := false
	if x.config('ytdl', v(false)).truthy() {
		posts := x.extract_posts_ytdl(profile_url)!
		if posts.len > 0 {
			return posts
		}
		ytdl_ = true
		x.log.warning('Could not extract TikTok user ${user_name} via yt-dlp or youtube-dl, attempting the extraction directly')
	}

	posts := x.extract_posts_api(profile_url, user_name)!
	if posts.len > 0 {
		return posts.keys()
	}

	mut message := 'Could not extract any posts from TikTok user ${user_name}'
	if !ytdl_ {
		message += ', try extracting post information using yt-dlp with the -o ytdl=true argument'
	}
	x.log.warning(message)
	return []
}

fn (mut x TiktokPosts) extract_posts_ytdl(profile_url string) ![]string {
	module_ := ytdl.import_module(x.config('module')) or {
		if value.error_name(err) !in ['ImportError', 'ModuleNotFoundError', 'SyntaxError',
			'IndentationError', 'TabError'] {
			return err
		}
		x.log.error("Cannot import module '${module_of(err)}'")
		x.log.traceback(err)
		return []
	}

	extr_opts := dict({
		'extract_flat':            v(true)
		'ignore_no_formats_error': v(true)
	})
	user_opts := dict({
		'retries':            if x.retries == max_i64 { v(math.inf(1)) } else { v(x.retries) }
		'socket_timeout':     x.timeout
		'nocheckcertificate': v(!x.verify.truthy())
		'playlist_items':     v(x.range.str())
	})
	if x.proxies.len > 0 {
		user_opts.set('proxy', if 'http' in x.proxies {
			v(x.proxies['http'])
		} else {
			value.none_
		})
	}

	cfgpath := x.cfgpath
	mut instance := ytdl.construct(module_,
		config:      fn [cfgpath] (key string) ?Value {
			return config.interpolate_opt(cfgpath, key)
		}
		log:         x.log
		user_opts:   user_opts
		system_opts: extr_opts
	)!

	// Transfer cookies to ytdl.
	if x.cookies.len() > 0 {
		instance.set_cookies(x.cookies.all())!
	}

	script := python.load('_gallery_dl_tiktok', source)!
	return script.call('extract_posts', [instance.object, v(profile_url)])!.strings()
}

// module_of is the attribute `name` of an ImportError, which is only in its message here. A
// SyntaxError has none.
fn module_of(err IError) string {
	if !value.error_name(err).ends_with('ImportError')
		&& value.error_name(err) != 'ModuleNotFoundError' {
		return ''
	}
	m := re.re(r"^No module named '([^']+)'|^cannot import name .+ from (?:partially initialized module )?'([^']+)'").search(err.msg()) or {
		return 'None'
	}
	return if m.has(1) { m.group(1) } else { m.group(2) }
}

fn (mut x TiktokPosts) extract_posts_api(profile_url string, user_name string) !map[string]Value {
	x.post_order = x.config('order-posts').or_(v('desc')).str()
	if x.post_order !in ['desc', 'asc', 'reverse', 'popular'] {
		x.post_order = 'desc'
	}
	sec_uid := x.extract_sec_uid(profile_url, user_name)!

	// If descending order is requested, opt for the more reliable legacy
	// endpoint instead of trying with the "newer", flakier endpoint.
	if x.post_order == 'desc' {
		return x.extract_posts_api_legacy(profile_url, sec_uid)!
	}

	if !x.user_provided_cookies {
		x.log.warning('${profile_url}: no cookies have been provided so the order-posts option will not ' +
			"take effect. You must provide cookies in order to extract a profile's posts in " +
			'non-descending order')
		return x.extract_posts_api_legacy(profile_url, sec_uid)!
	}

	if urls := x.extract_posts_api_order(profile_url, sec_uid) {
		if urls.len > 0 {
			return urls
		}
	} else {
		x.log.traceback(err)
	}

	x.log.error('${profile_url}: failed to extract user posts using post/item_list (make sure you ' +
		'provide valid cookies). Attempting with legacy creator/item_list endpoint that does not ' +
		'support post ordering')
	return x.extract_posts_api_legacy(profile_url, sec_uid)!
}

fn (mut x TiktokPosts) extract_posts_api_order(profile_url string, sec_uid string) !map[string]Value {
	post_item_list_request_type := match x.post_order {
		'asc', 'reverse' { '2' }
		'popular' { '1' }
		else { '0' }
	}

	mut request := new_post_item_list_request(x.range_predicate)
	if !execute(mut request, mut x.Tiktok, profile_url, {
		'secUid':                      sec_uid
		'post_item_list_request_type': post_item_list_request_type
		'count':                       '15'
		'needPinnedItemIds':           'false'
	})! {
		return map[string]Value{}
	}
	return request.generate_urls(profile_url, x.video, x.photo, x.audio)!
}

fn (mut x TiktokPosts) extract_posts_api_legacy(profile_url string, sec_uid string) !map[string]Value {
	mut request := new_creator_item_list_request(x.range_predicate)
	execute(mut request, mut x.Tiktok, profile_url, {
		'secUid': sec_uid
		'type':   '1'
		'count':  '15'
	})!
	return request.generate_urls(profile_url, x.video, x.photo, x.audio)!
}

struct TiktokReposts {
	Tiktok
}

fn (mut x TiktokReposts) items() ! {
	post_items(mut x)!
}

fn (mut x TiktokReposts) posts() ![]string {
	user_name := x.group(0)
	profile_url := '${x.root}/@${user_name}'

	query_parameters := {
		'secUid':                      x.extract_sec_uid(profile_url, user_name)!
		'post_item_list_request_type': '0'
		'needPinnedItemIds':           'false'
		'count':                       '15'
	}
	mut request := new_repost_item_list_request(x.range_predicate)
	execute(mut request, mut x.Tiktok, profile_url, query_parameters)!
	return request.generate_urls(profile_url, x.video, x.photo, x.audio)!.keys()
}

struct TiktokStories {
	Tiktok
}

fn (mut x TiktokStories) items() ! {
	post_items(mut x)!
}

fn (mut x TiktokStories) posts() ![]string {
	user_name := x.group(0)
	profile_url := '${x.root}/@${user_name}'

	query_parameters := {
		'authorId':     x.extract_author_id(profile_url, user_name)!
		'loadBackward': 'false'
		'count':        '5'
	}
	mut request := new_story_item_list_request()
	execute(mut request, mut x.Tiktok, profile_url, query_parameters)!
	return request.generate_urls(profile_url, x.video, x.photo, x.audio)!.keys()
}

struct TiktokLikes {
	Tiktok
}

fn (mut x TiktokLikes) items() ! {
	post_items(mut x)!
}

fn (mut x TiktokLikes) posts() ![]string {
	user_name := x.group(0)
	profile_url := '${x.root}/@${user_name}'

	query_parameters := {
		'secUid':                      x.extract_sec_uid(profile_url, user_name)!
		'post_item_list_request_type': '0'
		'needPinnedItemIds':           'false'
		'count':                       '15'
	}
	mut request := new_favorite_item_list_request(x.range_predicate)
	execute(mut request, mut x.Tiktok, profile_url, query_parameters)!
	return request.generate_urls(profile_url, x.video, x.photo, x.audio)!.keys()
}

struct TiktokSaved {
	Tiktok
}

fn (mut x TiktokSaved) items() ! {
	post_items(mut x)!
}

fn (mut x TiktokSaved) posts() ![]string {
	user_name := x.group(0)
	profile_url := '${x.root}/@${user_name}'

	query_parameters := {
		'secUid':                      x.extract_sec_uid(profile_url, user_name)!
		'post_item_list_request_type': '0'
		'needPinnedItemIds':           'false'
		'count':                       '15'
	}
	mut request := new_saved_post_item_list_request(x.range_predicate)
	execute(mut request, mut x.Tiktok, profile_url, query_parameters)!
	return request.generate_urls(profile_url, x.video, x.photo, x.audio)!.keys()
}

// TiktokFollowing extracts all of the stories of all of the users you follow.
struct TiktokFollowing {
	Tiktok
}

fn (mut x TiktokFollowing) items() ! {
	post_items(mut x)!
}

// posts attempts to extract all of the stories of all of the accounts the user follows.
fn (mut x TiktokFollowing) posts() ![]string {
	mut request := new_story_user_list_request()
	if !execute(mut request, mut x.Tiktok, x.url, {
		'storyFeedScene': '3'
		'count':          '15'
	})! {
		x.log.error('${x.url}: could not extract follower list, make sure you are using logged-in cookies')
	}
	users := request.generate_urls()
	if users.len == 0 {
		x.log.warning('${x.url}: No followers with stories could be extracted')
	}

	mut entries := map[string]Value{}
	// Batch all of the users up into groups of at most ten and use the
	// batch endpoint to improve performance. The response to the story user
	// list request may also include the user themselves, so skip them if
	// they ever turn up.
	for b in 0 .. (users.len + 9) / 10 {
		batch_number := b + 1
		user_batch := users#[b * 10..batch_number * 10]

		// Handle edge case where final batch is composed of a single user
		// and that user is the one we need to skip. If we don't handle this
		// here (or when we generate the author ID list later), we will
		// trigger an AssertionError for an empty author ID list.
		if user_batch.len == 1 {
			if x.is_current_user(user_batch[0].id)! {
				continue
			}
		}

		mut others := []User{}
		for user in user_batch {
			if !x.is_current_user(user.id)! {
				others << user
			}
		}
		x.log.info('TikTok user stories, batch ${batch_number}: ${others.map(it.profile_url).join(', ')}')

		// Since we've already extracted all of the author IDs, we should be
		// able to avoid having to request rehydration data (except for one
		// time, since it's required to make is_current_user() work), but
		// we should keep this mechanism in place for safety.
		mut author_ids := []string{}
		for user in others {
			author_ids << x.extract_author_id(user.profile_url, user.id.to_str()!)!
		}
		mut batch := new_story_batch_item_list_request()
		execute(mut batch, mut x.Tiktok, 'Batch ${batch_number}', {
			'authorIds':      author_ids.join(',')
			'storyCallScene': '2'
		})!
		// We technically don't need to have the correct user name in the
		// URL and it's easier to just ignore it here.
		for url, item in batch.generate_urls('https://www.tiktok.com/@_', x.video, x.photo, x.audio)! {
			entries[url] = item
		}
	}

	return entries.keys()
}

fn (mut x TiktokFollowing) is_current_user(user_id Value) !bool {
	x.ensure_rehydration_data_app_context_cache_is_populated()!
	context := x.rehydration_data_app_context_cache
	if !expr.contains(context, v('user'))! {
		return false
	}
	if !expr.contains(context.at('user')!, v('uid'))! {
		return false
	}
	return context.at('user', 'uid')! == user_id
}

// generate_headers randomizes the fingerprint of the HTTP headers in an attempt to avoid being blocked
// with HTTP Error 403.
fn generate_headers() map[string]string {
	mut headers := map[string]string{}
	for _ in 0 .. random.randint(3, 8) {
		name := randletters(8, 24)
		headers[name] = randletters(16, 32)
	}
	return headers
}

fn randletters(min i64, max i64) string {
	letters := 'bcdfghjklmnpqrstvwxz'
	mut s := ''
	for _ in 0 .. random.randint(min, max) {
		s += random.choice(letters.split(''))
	}
	return s
}
