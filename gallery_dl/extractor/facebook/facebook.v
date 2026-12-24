// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.facebook.com/
module facebook

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:[\w-]+\.)?facebook\.com'

// site is what the classes have in common.
const site = Class{
	category:      'facebook'
	directory_fmt: ['{category}', '{username}', '{title[:220]}{set_id:? (/)/}']
	filename_fmt:  '{id}.{extension}'
	archive_fmt:   '{id}.{extension}'
	root:          'https://www.facebook.com'
}

pub const classes = [
	Class{
		...site
		name:        'FacebookPhotoExtractor'
		subcategory: 'photo'
		pattern:     base_pattern + r'/(?:[^/?#]+/photos/[^/?#]+/|photo(?:.php)?/?\?(?:[^&#]+&)*fbid=)([^/?&#]+)[^/?#]*(?<!&setextract)$'
		example:     'https://www.facebook.com/photo/?fbid=PHOTO_ID'
		new:         fn () Site {
			return &FacebookPhoto{}
		}
	},
	Class{
		...site
		name:        'FacebookSetExtractor'
		subcategory: 'set'
		pattern:     base_pattern + r'/(?:(?:media/set|photo)/?\?(?:[^&#]+&)*set=([^&#]+)[^/?#]*(?<!&setextract)$|([^/?#]+/posts/[^?#]+)|photo/?\?(?:[^&#]+&)*fbid=([^/?&#]+)&set=([^/?&#]+)&setextract|(?:groups/)?(?:[^/?#]+/)?(?:permalink|posts)(?:\.php)?(?:/(\d+)|\?\w+=([^/?#]+))|events/[^/?#]+/\??post_id=(\d+))'
		example:     'https://www.facebook.com/media/set/?set=SET_ID'
		new:         fn () Site {
			return &FacebookSet{}
		}
	},
	Class{
		...site
		name:          'FacebookVideoExtractor'
		subcategory:   'video'
		directory_fmt: ['{category}', '{username}', '{subcategory}']
		pattern:       base_pattern + r'/(reel/|[^/?#]+/videos/|watch/?\?v=)([^/?&#]+)'
		example:       'https://www.facebook.com/watch/?v=VIDEO_ID'
		new:           fn () Site {
			return &FacebookVideo{}
		}
	},
	Class{
		...site
		name:          'FacebookInfoExtractor'
		subcategory:   'info'
		directory_fmt: ['{category}', '{username}']
		pattern:       base_pattern + r'/(?!media/|photo/|photo.php|watch/|permalink.php)(?:profile\.php\?id=|people/[^/?#]+/)?([^/?&#]+)/info'
		example:       'https://www.facebook.com/USERNAME/info'
		new:           fn () Site {
			return &FacebookInfo{}
		}
	},
	Class{
		...site
		name:        'FacebookAlbumsExtractor'
		subcategory: 'albums'
		pattern:     base_pattern + r'/(?!media/|photo/|photo.php|watch/|permalink.php)(?:profile\.php\?id=|people/[^/?#]+/)?([^/?&#]+)/photos_albums(?:/([^/?#]+))?'
		example:     'https://www.facebook.com/USERNAME/photos_albums'
		new:         fn () Site {
			return &FacebookAlbums{}
		}
	},
	Class{
		...site
		name:        'FacebookPhotosExtractor'
		subcategory: 'photos'
		pattern:     base_pattern + r'/(?!media/|photo/|photo.php|watch/|permalink.php)(?:profile\.php\?id=|people/[^/?#]+/)?([^/?&#]+)/photos(?:_by)?'
		example:     'https://www.facebook.com/USERNAME/photos'
		new:         fn () Site {
			return &FacebookPhotos{}
		}
	},
	Class{
		...site
		name:        'FacebookAvatarExtractor'
		subcategory: 'avatar'
		pattern:     base_pattern + r'/(?!media/|photo/|photo.php|watch/|permalink.php)(?:profile\.php\?id=|people/[^/?#]+/)?([^/?&#]+)/avatar'
		example:     'https://www.facebook.com/USERNAME/avatar'
		new:         fn () Site {
			return &FacebookAvatar{}
		}
	},
	Class{
		...site
		name:        'FacebookUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + r'/(?!media/|photo/|photo.php|watch/|permalink.php)(?:profile\.php\?id=|people/[^/?#]+/)?([^/?&#]+)/?(?:$|\?|#)'
		example:     'https://www.facebook.com/USERNAME'
		new:         fn () Site {
			return &FacebookUser{}
		}
	},
]

// Facebook is the base of the Facebook extractors.
struct Facebook {
	extractor.Extractor
mut:
	fallback_retries i64
	videos           Value
	author_followups bool
	detect_jump      bool
}

fn (mut x Facebook) init() ! {
	mut headers := &x.session.headers
	headers.set('Accept', 'text/html,application/xhtml+xml,application/xml;q=0.9,' +
		'image/avif,image/webp,image/png,image/svg+xml,*/*;q=0.8')
	headers.set('Sec-Fetch-Dest', 'empty')
	headers.set('Sec-Fetch-Mode', 'navigate')
	headers.set('Sec-Fetch-Site', 'same-origin')

	x.fallback_retries = x.config('fallback-retries', v(2)).int()
	if x.fallback_retries < 0 {
		x.fallback_retries = max_i64
	}
	x.videos = x.config('videos', v(true))
	x.author_followups = x.config('author-followups', v(false)).truthy()
	x.detect_jump = true
}

fn decode_all(txt string) !string {
	return text.unescape(decode_unicode_escape(txt)!).replace(r'\/', '/')
}

// first_of is the first of two texts that is not empty.
fn first_of(a string, b string) string {
	return if a != '' { a } else { b }
}

fn (mut x Facebook) parse_set_page(set_page string) !Value {
	directory := dict({
		'set_id':         v(first_of(text.extr(set_page, '"mediaSetToken":"', '"'), text.extr(set_page,
			'"mediasetToken":"', '"')))
		'username':       v(decode_all(first_of(text.extr(set_page,
			'"user":{"__isProfile":"User","name":"', '","'), text.extr(set_page,
			'"actors":[{"__typename":"User","name":"', '","')))!)
		'user_id':        v(text.extr(set_page, '"owner":{"__typename":"User","id":"', '"'))
		'user_pfbid':     v('')
		'title':          v(text.extr(set_page, '"title":{"', '}'))
		'first_photo_id': v(first_of(text.extr(set_page,
			'{"__typename":"Photo","__isMedia":"Photo","', '","creation_story"').all_after_last('"id":"'),
			text.extr(set_page, '{"__typename":"Photo","id":"', '"')))
	})

	title := directory.get('title').s
	if title != '' {
		if data := util.json_loads('{"' + title + '}') {
			directory.set('title', data.get('text'))
		} else {
			x.log.debug("Failed to extract 'title' metadata")
			x.log.traceback(err)
		}
	}
	user_id := directory.get('user_id').s
	if user_id.starts_with('pfbid') {
		directory.set('user_pfbid', user_id)
		mut id := first_of(text.extr(set_page, '"actors":[{"__typename":"User","id":"', '"'),
			text.extr(set_page, '"userID":"', '"'))
		if id == '' {
			id = directory.get('set_id').s.split('.')[1] or {
				return value.new_error('IndexError', 'list index out of range')
			}
		}
		directory.set('user_id', id)
	}

	return directory
}

fn parse_photo_page(photo_page string) !Value {
	url := decode_all(text.extr(photo_page, ',"image":{"uri":"', '","'))!
	photo := dict({
		'id':            v(text.extr(photo_page, '"__isNode":"Photo","id":"', '"'))
		'set_id':        v(text.extr(photo_page,
			r'"url":"https:\/\/www.facebook.com\/photo\/?fbid=', '"').all_after_last('&set='))
		'username':      v(decode_all(text.extr(photo_page, '"owner":{"__typename":"User","name":"',
			'"'))!)
		'user_id':       v(text.extr(photo_page, '"owner":{"__typename":"User","id":"', '"'))
		'user_pfbid':    v('')
		'caption':       v(decode_all(text.extr(photo_page, '"message":{"delight_ranges"',
			'"},"message_preferred_body"').all_after_last('],"text":"'))!)
		'date':          v(dt.parse_ts(first_of(text.extr(photo_page, r'\"publish_time\":',
			','), text.extr(photo_page, '"created_time":', ','))))
		'url':           v(url)
		'next_photo_id': v(first_of(text.extr(photo_page,
			'"nextMediaAfterNodeId":{"__typename":"Photo","id":"', '"'), text.extr(photo_page,
			'"nextMedia":{"edges":[{"node":{"__typename":"Photo","id":"', '"')))
	})

	user_id := photo.get('user_id').s
	if user_id.starts_with('pfbid') {
		photo.set('user_pfbid', user_id)
		photo.set('user_id', text.extr(photo_page, r'\"content_owner_id_new\":\"', r'\"'))
	}

	if !photo.get('next_photo_id').truthy() {
		photo.set('_next_video', true)
		photo.set('next_photo_id', text.extr(photo_page,
			'"nextMedia":{"edges":[{"node":{"__typename":"Video","id":"', '"'))
	}

	text.nameext_from_url(url, photo)

	followups_ids := new_list()
	photo.set('followups_ids', followups_ids)
	for comment_raw in text.extract_iter(photo_page, '{"node":{"id"', '"cursor":null}') {
		if comment_raw.contains('"is_author_original_poster":true')
			&& comment_raw.contains('{"__typename":"Photo","id":"') {
			followups_ids.push(text.extr(comment_raw, '{"__typename":"Photo","id":"', '"'))
		}
	}

	return photo
}

fn parse_post_page(post_page string) !Value {
	first_photo_url := text.extr(text.extr(post_page, '"__isMedia":"Photo"', '"target_group"'),
		'"url":"', ',').replace(r'\/', '/').trim_right('"}')

	post := new_dict()
	if post_page.count('"__isMedia":"Photo"') > 2 {
		// Upstream finds nothing in the URL: it looks for a quotation mark that is not there any more.
		post.set('set_id', first_of(text.extr(post_page, '{"mediaset_token":"', '"'), text.extr(first_photo_url,
			'set=', '"').all_before_last('&')))
	} else {
		post.set('set_id', value.none_)
	}

	txt := text.extr(post_page, ',"text":"', '"},')
	post.set('post_text', util.json_loads('"' + txt + '"')!)
	post.set('post_photo', first_photo_url)
	return post
}

// parse_video_page returns the metadata of a video and of its audio.
fn parse_video_page(video_page string) !(Value, Value) {
	user := first_of(text.extr(video_page, '"video_owner":{"__typename":"User",', '],'), text.extr(video_page,
		'"media":{"__typename":"Video","owner":{"__typename":"User",', '},'))

	video := dict({
		'id':       v(text.extr(video_page, r'\"video_id\":\"', r'\"'))
		'date':     v(dt.parse_ts(text.extr(video_page, r'\"publish_time\":', ',')))
		'username': v(decode_all(text.extr(user, '"name":"', '","'))!)
		'user_id':  v(text.extr(user, '"id":"', '"'))
		'type':     v('video')
	})

	first_video_raw := text.extr(video_page, '"permalink_url"', r'\/Period>\u003C\/MPD>')

	audio := video.merge(dict({
		'url':  v(decode_all(text.extr(text.extr(first_video_raw, 'AudioChannelConfiguration',
			r'BaseURL>\u003C'), 'BaseURL>', r'\u003C\/'))!)
		'type': v('audio')
	}))

	urls := new_dict()
	video.set('urls', urls)

	for raw_url in text.extract_iter(first_video_raw, r'FBQualityLabel=\"', r'\u003C\/BaseURL>') {
		resolution := raw_url.all_before(r'\"')
		_, base_url := raw_url.split_once('BaseURL>') or {
			return value.new_error('IndexError', 'list index out of range')
		}
		urls.set(resolution, decode_all(base_url)!)
	}

	if urls.truthy() {
		mut url := ''
		mut best := i64(min_i64)
		for resolution, val in urls.items() {
			height := text.parse_int(value.slice(resolution, 0, -1))
			if height > best {
				url, best = val.s, height
			}
		}
		video.set('url', url)

		text.nameext_from_url(url, video)
		audio.set('filename', video.at('filename')!)
		audio.set('extension', 'm4a')
	} else {
		native_url := text.extr(video_page, '"browser_native_hd_url":"', '"')
		if native_url != '' {
			url := util.json_loads('"' + native_url + '"')!
			video.set('url', url)
			text.nameext_from_url(url.str(), video)
		}
	}

	return video, audio
}

fn (mut x Facebook) photo_page_request_wrapper(url string) !string {
	left_off_txt := if url.ends_with('&set=') {
		''
	} else {
		'\nYou can use this URL to continue from where you left off (added "&setextract"): \n' +
			url + '&setextract'
	}

	res := x.request(url)!

	if res.url.starts_with(x.root + '/login') {
		return exception.auth_required([],
			message: 'You must be logged in to continue viewing images.' + left_off_txt
		)
	}

	if res.content()!.bytestr().contains('{"__dr":"CometErrorRoot.react"}') {
		return exception.abort("You've been temporarily blocked from viewing images.\n" +
			'Please try using a different account, using a VPN or waiting before you retry.' +
			left_off_txt)
	}

	return res.text()
}

fn (mut x Facebook) extract_set(set_data Value) ! {
	set_id := set_data.at('set_id')!.str()
	mut all_photo_ids := [set_data.at('first_photo_id')!.str()]
	mut videos := []string{}

	mut retries := i64(0)
	mut i := 0

	for i < all_photo_ids.len {
		photo_id := all_photo_ids[i]
		is_video := photo_id in videos
		photo_url := if is_video {
			'${x.root}/${set_data.at('user_id')!}/videos/${set_id}/${photo_id}'
		} else {
			'${x.root}/photo/?fbid=${photo_id}&set=${set_id}'
		}
		photo_page := x.photo_page_request_wrapper(photo_url)!

		photo := parse_photo_page(photo_page)!
		photo.set('num', i + 1)

		if x.author_followups {
			for followup_id in photo.at('followups_ids')!.strings() {
				if followup_id !in all_photo_ids {
					x.log.debug('Found a followup in comments: ${followup_id}')
					all_photo_ids << followup_id
				}
			}
		}

		if photo.at('url')!.truthy() {
			retries = 0
			photo.update(set_data)
			x.yield_directory(photo)!
			x.yield_url(photo.at('url')!.str(), photo)!
		} else if !is_video {
			if retries < x.fallback_retries && x.interval_429.set {
				seconds := x.interval_429.get(int(retries + 1))
				x.log.warning('Failed to find photo download URL for ${photo_url}. Retrying in ${v(seconds)} seconds.')
				x.wait(seconds: seconds, reason: '429 Too Many Requests')!
				retries++
				continue
			}
			x.log.error('Failed to find photo download URL for ${photo_url}. Skipping.')
			retries = 0
		}

		id := photo.at('id')!
		next_photo_id := photo.at('next_photo_id')!
		if !next_photo_id.truthy() {
			x.log.debug("Can't find next image in the set. Extraction is over.")
		} else if next_photo_id.s in all_photo_ids {
			if next_photo_id != id {
				x.log.debug("Detected a loop in the set, it's likely finished. Extraction is over.")
			}
		} else if x.detect_jump && !set_id.starts_with('pcb.') && !is_video && id.truthy()
			&& (next_photo_id.to_int()!.int() >> 1) > id.to_int()!.int() {
			x.log.info('Detected possible jump to the beginning of the set. (${id} -> ${next_photo_id})')
			if x.config('loop', v(true)).truthy() {
				all_photo_ids << next_photo_id.s
			}
		} else {
			all_photo_ids << next_photo_id.s
			if photo.get('_next_video').truthy() {
				videos << next_photo_id.s
			}
		}

		i++
	}
}

// profile is the cached extract_profile_page().
fn (mut x Facebook) profile(url string) !Value {
	return x.cache('facebook._extract_profile_page-${url}', fn [mut x, url] () !Value {
		return x.extract_profile_page(url)!
	})!
}

fn (mut x Facebook) extract_profile_page(url string) !Value {
	for tries := i64(0); tries <= x.fallback_retries; tries++ {
		page := x.request(url)!.text()

		if (value.slice(page, 0, 3000).index('>Page Not Found</title>') or { 0 }) > 0 {
			break
		}
		if page.contains('"props":{"title":"This content isn\'t available right now"') {
			return exception.auth_required(['authenticated cookies'],
				resource: 'profile'
				message:  "This content isn't available right now"
			)
		}

		set_id := extract_profile_set_id(page)
		user := x.extract_profile_user(page)
		if set_id != '' || user.truthy() {
			user.set('set_id', set_id)
			return user
		}

		x.log.debug('Got empty profile photos page, retrying...')
	}
	return new_dict()
}

fn extract_profile_set_id(profile_photos_page string) string {
	set_ids_raw := text.extr(profile_photos_page, '"pageItems"', '"page_info"')

	return first_of(text.extr(set_ids_raw, 'set=', '"').all_before_last('&'), text.extr(set_ids_raw,
		r'\/photos\/', r'\/'))
}

fn (mut x Facebook) extract_profile_user(page string) Value {
	data := text.extr(page, '","user":{"', '},"viewer":{')

	user := util.json_loads('{"' + data + '}') or {
		x.log.debug('Failed to extract user data: ${data}')
		return new_dict()
	}
	complete_user(user, page) or {}
	return user
}

fn complete_user(user Value, page string) ! {
	user_id := user.at('id')!.as_str('startswith')!
	if user_id.starts_with('pfbid') {
		user.set('user_pfbid', user_id)
		user.set('id', text.extr(page, '"userID":"', '"'))
	}
	user.set('username', first_of(text.extr(page, '"userVanity":"', '"'), text.extr(page,
		'"vanity":"', '"')))
	tabs := new_list()
	for edge in user.at('profile_tabs', 'profile_user', 'timeline_nav_app_sections', 'edges')!.iter()! {
		tabs.push(edge.at('node')!)
	}
	user.set('profile_tabs', tabs)

	bio := text.extr(page, '"best_description":{"text":"', '"')
	if bio != '' {
		user.set('biography', decode_all(bio)!)
	} else if pos := page.index('"__module_operation_ProfileCometTileView_profileT') {
		user.set('biography', decode_all(text.rextr(page, '"text":"', '"', pos: pos))!)
	} else {
		user.set('biography', text.unescape(text.remove_html(text.extr(page, '</span></span></h2>',
			'<ul>'))))
	}
}

// photo_items is FacebookPhotoExtractor.items(), which the extractor of sets needs as well.
fn (mut x Facebook) photo_items(photo_id string) ! {
	photo_url := '${x.root}/photo/?fbid=${photo_id}&set='
	photo_page := x.photo_page_request_wrapper(photo_url)!

	mut i := 1
	photo := parse_photo_page(photo_page)!
	photo.set('num', i)

	set_url := '${x.root}/media/set/?set=${photo.at('set_id')!}'
	set_page := x.request(set_url)!.text()

	directory := x.parse_set_page(set_page)!

	for key in ['set_id', 'title', 'user_id', 'user_pfbid', 'username'] {
		if !directory.get(key).truthy() {
			directory.set(key, photo.get(key))
		} else if !photo.get(key).truthy() {
			photo.set(key, directory.get(key))
		}
	}

	x.yield_directory(directory)!
	x.yield_url(photo.at('url')!.str(), photo)!

	if x.author_followups {
		for comment_photo_id in photo.at('followups_ids')!.strings() {
			comment_page := x.photo_page_request_wrapper('${x.root}/photo/?fbid=${comment_photo_id}&set=')!
			comment_photo := parse_photo_page(comment_page)!
			i++
			comment_photo.set('num', i)
			x.yield_url(comment_photo.at('url')!.str(), comment_photo)!
		}
	}
}

struct FacebookPhoto {
	Facebook
}

fn (mut x FacebookPhoto) items() ! {
	x.photo_items(x.group(0))!
}

struct FacebookSet {
	Facebook
}

fn (mut x FacebookSet) items() ! {
	path, first_pid := x.group(1), x.group(2)
	mut set_id := first_of(x.group(0), x.group(3))

	mut post := value.none_
	if path != '' {
		post_url := '${x.root}/${path}'
		post_page := x.request(post_url)!.text()
		post = parse_post_page(post_page)!

		set_id = post.get('set_id').or_none(v('')).s
		if set_id == '' {
			x.kwdict.update(post)
			_, _, query := text.partition(post.get('post_photo').s, '?')
			x.photo_items(text.parse_query(query).at('fbid')!.str())!
			return
		}
		x.detect_jump = false
	} else if set_id == '' {
		set_id = 'pcb.' + first_of(x.group(4), first_of(x.group(5), x.group(6)))
	}

	set_url := '${x.root}/media/set/?set=${set_id}'
	set_page := x.request(set_url)!.text()
	set_data := x.parse_set_page(set_page)!
	if first_pid != '' {
		set_data.set('first_photo_id', first_pid)
	}
	if post.truthy() {
		set_data.update(post)
	}

	x.extract_set(set_data)!
}

struct FacebookVideo {
	Facebook
}

fn (mut x FacebookVideo) items() ! {
	video_url := '${x.root}/reel/${x.group(1)}'
	video_page := x.request(video_url)!.text()

	video, audio := parse_video_page(video_page)!

	if !video.has('url') {
		return
	}

	x.yield_directory(video)!

	if x.videos == v('ytdl') {
		x.yield_url('ytdl:' + video_url, video)!
	} else if x.videos.truthy() {
		x.yield_url(video.at('url')!.str(), video)!
		audio_url := audio.at('url')!.str()
		if audio_url != '' {
			x.yield_url(audio_url, audio)!
		}
	}
}

struct FacebookInfo {
	Facebook
}

fn (mut x FacebookInfo) items() ! {
	user := x.profile('${x.root}/${x.group(0)}')!
	x.yield_directory(user.copy())!
}

struct FacebookAlbums {
	Facebook
}

fn (mut x FacebookAlbums) items() ! {
	profile := x.group(0)
	name := text.lower(x.group(1))
	url := '${x.root}/${profile}/photos_albums'
	page := x.request(url)!.text()

	pos := page.index('"TimelineAppCollectionAlbumsRenderer","collection":{"id":"') or { return }

	items, end := text.extract(page, '},"pageItems":', '}}},', pos)
	if end == pos {
		return value.new_error('TypeError', "unsupported operand type(s) for +: 'NoneType' and 'str'")
	}
	edges := util.json_loads(items + '}}')!.at('edges')!

	// TODO: use /graphql API endpoint
	for edge in edges.iter()! {
		node := edge.at('node')!
		album := node.at('node')!
		title := node.at('title', 'text')!
		album.set('title', title)
		if x.has_group(1) && name != text.lower(title.as_str('lower')!) {
			continue
		}
		album.set('_extractor', 'FacebookSetExtractor')
		img := node.at('image')!
		album.set('thumbnail', if img.truthy() { img.at('uri')! } else { img })
		x.yield_queue(album.at('url')!.str(), album)!
	}
}

struct FacebookPhotos {
	Facebook
}

fn (mut x FacebookPhotos) items() ! {
	set_id := x.profile('${x.root}/${x.group(0)}/photos_by')!.get('set_id')
	if !set_id.truthy() {
		x.log.warning("Failed to extract profile 'set_id'")
		return
	}

	set_url := '${x.root}/media/set/?set=${set_id}'
	set_page := x.request(set_url)!.text()
	set_data := x.parse_set_page(set_page)!
	x.extract_set(set_data)!
}

struct FacebookAvatar {
	Facebook
}

fn (mut x FacebookAvatar) items() ! {
	user := x.profile('${x.root}/${x.group(0)}/photos_by')!
	mut avatar := value.none_
	mut directory := value.none_

	profile_photo := user.get('profilePhoto')
	if profile_photo.truthy() {
		avatar_page_url := profile_photo.at('url')!.str()
		avatar_page := x.photo_page_request_wrapper(avatar_page_url)!

		avatar = parse_photo_page(avatar_page)!
		avatar.set('count', 1)
		avatar.set('num', 1)
		avatar.set('type', 'avatar')

		set_url := '${x.root}/media/set/?set=${avatar.at('set_id')!}'
		set_page := x.request(set_url)!.text()
		directory = x.parse_set_page(set_page)!
	} else {
		mut url := ''
		for key in ['profilePicLarge', 'profilePicMedium', 'profilePicSmall'] {
			picture := user.get(key)
			if picture.truthy() {
				url = picture.at('uri')!.str()
				break
			}
		}
		if url == '' {
			return
		}

		directory = dict({
			'set_id':     v('')
			'username':   user.get('username')
			'user_id':    user.get('id')
			'user_pfbid': user.get('user_pfbid')
			'title':      v('Profile pictures')
		})
		user_avatar := user.get('user_avatar')
		avatar = text.nameext_from_url(url, directory.merge(dict({
			'id':    if user_avatar.truthy() { user_avatar.get('id') } else { user_avatar }
			'url':   v(url)
			'count': v(1)
			'type':  v('avatar')
		})))
	}

	x.yield_directory(directory)!
	x.yield_url(avatar.at('url')!.str(), avatar)!
}

struct FacebookUser {
	Facebook
}

fn (mut x FacebookUser) items() ! {
	base := '${x.root}/${x.group(0)}/'
	x.dispatch_extractors([
		['FacebookInfoExtractor', base + 'info'],
		['FacebookAvatarExtractor', base + 'avatar'],
		['FacebookPhotosExtractor', base + 'photos'],
		['FacebookAlbumsExtractor', base + 'photos_albums'],
	], default: ['photos'])!
}
