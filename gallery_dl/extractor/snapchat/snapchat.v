// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.snapchat.com/
module snapchat

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?snapchat\.com'

// site is what the classes have in common.
const site = Class{
	category:       'snapchat'
	directory_fmt:  ['{category}', '{user}']
	filename_fmt:   '{date} {id}{num:?_//>02} {title[b:150]}{file_id:? [/]/}.{extension}'
	archive_fmt:    '{date}_{id}_{num}_{file_id}'
	root:           'https://www.snapchat.com'
	cookies_domain: '.snapchat.com'
}

pub const classes = [
	Class{
		...site
		name:        'SnapchatAvatarExtractor'
		subcategory: 'avatar'
		pattern:     base_pattern + r'/(?:@|add/)([^/\?#]+)/avatar'
		example:     'https://www.snapchat.com/@username/avatar'
		new:         fn () Site {
			return &SnapchatAvatar{}
		}
	},
	Class{
		...site
		name:        'SnapchatStoryExtractor'
		subcategory: 'story'
		pattern:     base_pattern + r'/(?:@|add/)([^/\?#]+)/(?:highlight/)?[^/\?#]{20,}'
		example:     'https://www.snapchat.com/@username/highlight/c3050cba-2f43-4e06-8ac4-d79069bac22f'
		new:         fn () Site {
			return &SnapchatStory{}
		}
	},
	Class{
		...site
		name:        'SnapchatSpotlightExtractor'
		subcategory: 'spotlight'
		pattern:     base_pattern + r'/(?:(?:@|add/)([^/\?#]+)/)?spotlight/[^/\?#]+'
		example:     'https://www.snapchat.com/spotlight/W7_EDlXWTBiXAEEniNoMPwAAYdGFzb3FpYXVuAZqDMm6sAZqDMm6VAAAAAQ'
		new:         fn () Site {
			return &SnapchatSpotlight{}
		}
	},
	Class{
		...site
		name:        'SnapchatStoriesExtractor'
		subcategory: 'stories'
		pattern:     base_pattern + r'/(?:@|add/)([^/\?#]+)/(?:stories|highlights)'
		example:     'https://www.snapchat.com/@username/stories'
		new:         fn () Site {
			return &SnapchatStories{}
		}
	},
	Class{
		...site
		name:        'SnapchatSpotlightsExtractor'
		subcategory: 'spotlights'
		pattern:     base_pattern + r'/(?:@|add/)([^/\?#]+)/spotlights'
		example:     'https://www.snapchat.com/@username/spotlights'
		new:         fn () Site {
			return &SnapchatSpotlights{}
		}
	},
	Class{
		...site
		name:        'SnapchatUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?:@|add/)([^/\?#]+)$'
		example:     'https://www.snapchat.com/@username'
		new:         fn () Site {
			return &SnapchatUser{}
		}
	},
]

struct Snapchat {
	extractor.Extractor
}

fn (mut x Snapchat) request_next_data(url string) !Value {
	html := x.request(url)!.text()
	data := x.extract_nextdata(html)!
	return data.at('props', 'pageProps')!
}

fn extract_avatar(next_data Value) !(string, Value) {
	metadata := next_data.at('userProfile', 'publicProfileInfo')!.copy()

	picture_url := metadata.at('profilePictureUrl')!
	text.nameext_from_url(if picture_url.is_str() { picture_url.str() } else { '' }, metadata)
	mut timestamp := metadata.at('lastUpdateTimestampMs', 'value') or {
		metadata.at('creationTimestampMs', 'value')!
	}
	// Ignore the milliseconds from the timestamp.
	timestamp = v(value.slice(timestamp.str(), 0, -3))

	username := metadata.at('username')!
	url := picture_url.as_str('rpartition')!
	_, _, name := text.rpartition(url, '/')
	file_id, _, _ := text.rpartition(name, '.')
	metadata.update(value.dict({
		'type':      v('avatar')
		// Unfortunately, the file extension is non-standard.
		// We'll need to overwrite it.
		'extension': v('jpg')
		'date':      v(dt.parse_ts(timestamp))
		'id':        username
		'file_id':   v(file_id)
		'num':       v(0)
		'url':       v(url)
		'user':      next_data.at('user')!
	}))

	return url, metadata
}

fn extract_story_list(next_data Value) !Value {
	return next_data.at('curatedHighlights')!.copy()
}

fn extract_story(next_data Value) !Value {
	if next_data.has('highlight') {
		return next_data.at('highlight')!.copy()
	}
	return next_data.at('story')!.copy()
}

fn extract_spotlight_list(next_data Value) !Value {
	return next_data.at('spotlightHighlights')!.copy()
}

fn extract_spotlight_feed(next_data Value) !Value {
	return next_data.at('spotlightFeed', 'spotlightStories')!.copy()
}

fn extract_post(data Value, item Value, default_title string) !(string, Value) {
	media_url := item.at('snapUrls', 'mediaUrl')!
	text.nameext_from_url(if media_url.is_str() { media_url.str() } else { '' }, data)
	timestamp := item.at('timestampInSec', 'value')!
	// 0: image, 1: video.
	is_image := item.at('snapMediaType')! == v(0)
	title := data.at('storyTitle', 'value') or { v(default_title) }
	mut id := item.at('snapId', 'value')!
	if !id.truthy() {
		id = if data.has('highlightId') {
			data.at('highlightId', 'value')!
		} else {
			data.at('storyId', 'value')!
		}
	}
	num := item.at('snapIndex')!.int() + 1
	url := media_url.as_str('partition')!

	data.update(item)
	data.update(value.dict({
		'type':      v(if is_image { 'image' } else { 'video' })
		// Unfortunately, the file extension is non-standard.
		// We'll need to overwrite it.
		'extension': v(if is_image { 'jpg' } else { 'mp4' })
		'date':      v(dt.parse_ts(timestamp))
		'id':        id
		'num':       v(num)
		'title':     title
		'file_id':   v(text.filename_from_url(url))
		'url':       v(url)
	}))

	return url, data
}

fn extract_story_item(story_data Value, snap_item Value) !(string, Value) {
	return extract_post(story_data, snap_item, 'Snapchat Story')!
}

fn extract_spotlight_item(spotlight_data Value, snap_item Value) !(string, Value) {
	return extract_post(spotlight_data, snap_item, 'Snapchat Spotlight')!
}

// SnapchatAvatar extracts a Snapchat user's avatar.
struct SnapchatAvatar {
	Snapchat
}

fn (mut x SnapchatAvatar) items() ! {
	user := x.group(0)
	profile_url := '${x.root}/@${user}'
	next_data := x.request_next_data(profile_url)!
	next_data.set('user', user)

	avatar_url, avatar_data := extract_avatar(next_data)!
	x.yield_directory(avatar_data)!
	x.yield_url(avatar_url, avatar_data)!
}

// SnapchatStory extracts an individual or timed story.
//
// The {20,} of its pattern stops /stories and /spotlights URLs from matching with this one. It is used
// to match against "timed" stories such as this one:
// https://www.snapchat.com/@snackattackshow/
// PnJFM8uuTRWo90OsrEH5pwAAgeGZvd2RrZGxxAZ1I2NonAZ1I2NmfAAAAAA.
struct SnapchatStory {
	Snapchat
}

fn (mut x SnapchatStory) items() ! {
	next_data := x.request_next_data(x.url)!
	story_data := extract_story(next_data)!
	if next_data.has('publicUserProfile') {
		story_data.set('user', next_data.at('publicUserProfile', 'username')!)
	} else {
		public_profile_info := next_data.at('userProfile', 'publicProfileInfo')!
		story_data.set('user', public_profile_info.at('username')!)
	}

	x.yield_directory(story_data)!
	for num, snap in story_data.at('snapList')!.iter()! {
		url, story_item_data := extract_story_item(story_data.copy(), snap) or {
			x.log.traceback(err)
			x.log.error('${x.url}: Failed to extract story item ${num + 1} (${exception.name(err)}: ${err.msg()})')
			continue
		}
		x.yield_url(url, story_item_data)!
	}
}

// SnapchatSpotlight extracts an individual spotlight post.
struct SnapchatSpotlight {
	Snapchat
}

fn (mut x SnapchatSpotlight) items() ! {
	next_data := extract_spotlight_feed(x.request_next_data(x.url)!)!
	spotlight_data := next_data.idx(0)!.at('story')!.copy()
	spotlight_data.set('metadata', next_data.idx(0)!.at('metadata')!.copy())
	creator := spotlight_data.at('metadata', 'videoMetadata', 'creator')!
	spotlight_data.set('user', creator.at('personCreator', 'username')!)

	x.yield_directory(spotlight_data)!
	for num, snap in spotlight_data.at('snapList')!.iter()! {
		url, spotlight_item_data := extract_spotlight_item(spotlight_data.copy(), snap) or {
			x.log.traceback(err)
			x.log.error('${x.url}: Failed to extract spotlight item ${num + 1} (${exception.name(err)}: ${err.msg()})')
			continue
		}
		x.yield_url(url, spotlight_item_data)!
	}
}

// State is what upstream keeps in the class SnapchatLimitedSupportExtractor itself.
@[heap]
struct State {
mut:
	user_has_been_alerted bool
}

const state_ = &State{}

fn state() &State {
	return unsafe { state_ }
}

// SnapchatLimitedSupport notifies the user that this subcategory is only partially supported.
struct SnapchatLimitedSupport {
	Snapchat
}

fn (mut x SnapchatLimitedSupport) init() ! {
	mut s := state()
	if !s.user_has_been_alerted {
		mut subcategory := x.subcategory
		if subcategory == 'user' {
			subcategory += 's'
		}
		x.log.warning('Be aware that support for Snapchat ${subcategory} is limited, you may not be able to download every post!')
		s.user_has_been_alerted = true
	}
}

// request_user is how items() of the extractors for a user begins.
fn (mut x SnapchatLimitedSupport) request_user() !Value {
	user := x.group(0)
	profile_url := '${x.root}/@${user}'
	next_data := x.request_next_data(profile_url)!
	next_data.set('user', user)

	x.yield_directory(next_data)!
	return next_data
}

fn (mut x SnapchatLimitedSupport) stories(next_data Value) ! {
	story_list := extract_story_list(next_data)!
	for num, story in story_list.iter()! {
		for item_num, snap in story.at('snapList')!.iter()! {
			url, story_data := extract_story_item(story.copy(), snap) or {
				x.log.traceback(err)
				x.log.error('${x.url}: Failed to extract item ${item_num + 1} of story ${num + 1} (${exception.name(err)}: ${err.msg()})')
				continue
			}
			story_data.set('user', x.group(0))
			x.yield_url(url, story_data)!
		}
	}
}

fn (mut x SnapchatLimitedSupport) spotlights(next_data Value) ! {
	spotlight_list := extract_spotlight_list(next_data)!
	for num, spotlight in spotlight_list.iter()! {
		for item_num, snap in spotlight.at('snapList')!.iter()! {
			url, spotlight_data := extract_spotlight_item(spotlight.copy(), snap) or {
				x.log.traceback(err)
				x.log.error('${x.url}: Failed to extract item ${item_num + 1} of spotlight ${num + 1} (${exception.name(err)}: ${err.msg()})')
				continue
			}
			spotlight_data.set('user', x.group(0))
			x.yield_url(url, spotlight_data)!
		}
	}
}

// SnapchatStories extracts every [known] story belonging to a single Snapchat user.
struct SnapchatStories {
	SnapchatLimitedSupport
}

fn (mut x SnapchatStories) items() ! {
	next_data := x.request_user()!
	x.stories(next_data)!
}

// SnapchatSpotlights extracts every [known] spotlight belonging to a single Snapchat user.
struct SnapchatSpotlights {
	SnapchatLimitedSupport
}

fn (mut x SnapchatSpotlights) items() ! {
	next_data := x.request_user()!
	x.spotlights(next_data)!
}

// SnapchatUser is for a Snapchat user profile.
struct SnapchatUser {
	SnapchatLimitedSupport
}

fn (mut x SnapchatUser) items() ! {
	next_data := x.request_user()!

	x.avatar(next_data)!
	x.stories(next_data)!
	x.spotlights(next_data)!
}

fn (mut x SnapchatUser) avatar(next_data Value) ! {
	avatar_url, avatar_data := extract_avatar(next_data) or {
		x.log.traceback(err)
		x.log.error('${x.url}: Failed to extract avatar (${exception.name(err)}: ${err.msg()})')
		return
	}
	x.yield_url(avatar_url, avatar_data)!
}
