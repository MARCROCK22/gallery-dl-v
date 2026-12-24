// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Misskey instances
module misskey

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

const family = extractor.new_family('misskey', [
	Instance{
		category: 'misskey.io'
		root:     'https://misskey.io'
		pattern:  r'misskey\.io'
	},
	Instance{
		category: 'misskey.design'
		root:     'https://misskey.design'
		pattern:  r'misskey\.design'
	},
	Instance{
		category: 'misskey.art'
		root:     'https://misskey.art'
		pattern:  r'misskey\.art'
	},
	Instance{
		category: 'sushi.ski'
		root:     'https://sushi.ski'
		pattern:  r'sushi\.ski'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:  'misskey'
	directory_fmt: ['misskey', '{instance}', '{user[username]}']
	filename_fmt:  '{category}_{id}_{file[id]}.{extension}'
	archive_fmt:   '{id}_{file[id]}'
	family:        family
}

pub const classes = [
	Class{
		...site
		name:        'MisskeyUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     '/(@[^/?#]+|users/[^/?#]+)/?\$'
		example:     'https://misskey.io/@USER'
		new:         fn () Site {
			return &MisskeyUser{}
		}
	},
	Class{
		...site
		name:        'MisskeyNotesExtractor'
		subcategory: 'notes'
		pattern:     '/(@[^/?#]+|users/[^/?#]+)/notes'
		example:     'https://misskey.io/@USER/notes'
		new:         fn () Site {
			return &MisskeyNotes{}
		}
	},
	Class{
		...site
		name:        'MisskeyInfoExtractor'
		subcategory: 'info'
		pattern:     '/(@[^/?#]+|users/[^/?#]+)/info'
		example:     'https://misskey.io/@USER/info'
		new:         fn () Site {
			return &MisskeyInfo{}
		}
	},
	Class{
		...site
		name:        'MisskeyAvatarExtractor'
		subcategory: 'avatar'
		pattern:     '/(@[^/?#]+|users/[^/?#]+)/avatar'
		example:     'https://misskey.io/@USER/avatar'
		new:         fn () Site {
			return &MisskeyImage{
				type_: 'avatar'
				key:   'avatarUrl'
			}
		}
	},
	Class{
		...site
		name:        'MisskeyBackgroundExtractor'
		subcategory: 'background'
		pattern:     '/(@[^/?#]+|users/[^/?#]+)/ba(?:nner|ckground)'
		example:     'https://misskey.io/@USER/banner'
		new:         fn () Site {
			return &MisskeyImage{
				type_: 'background'
				key:   'bannerUrl'
			}
		}
	},
	Class{
		...site
		name:        'MisskeyFollowingExtractor'
		subcategory: 'following'
		pattern:     '/(@[^/?#]+|users/[^/?#]+)/following'
		example:     'https://misskey.io/@USER/following'
		new:         fn () Site {
			return &MisskeyFollowing{}
		}
	},
	Class{
		...site
		name:        'MisskeyNoteExtractor'
		subcategory: 'note'
		pattern:     r'/notes/(\w+)'
		example:     'https://misskey.io/notes/98765'
		new:         fn () Site {
			return &MisskeyNote{}
		}
	},
	Class{
		...site
		name:        'MisskeyFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     '/(?:my|api/i)/favorites'
		example:     'https://misskey.io/my/favorites'
		new:         fn () Site {
			return &MisskeyFavorite{}
		}
	},
	Class{
		...site
		name:          'MisskeyEmojiExtractor'
		subcategory:   'emoji'
		directory_fmt: ['misskey', '{instance}', 'Emoji', "{emoji_category|''}"]
		filename_fmt:  '{name|filename}.{extension}'
		archive_fmt:   'E/{filename}'
		pattern:       '/about'
		example:       'https://misskey.io/about'
		new:           fn () Site {
			return &MisskeyEmoji{}
		}
	},
]

// Misskey is the base of the Misskey extractors.
struct Misskey {
	extractor.Extractor
mut:
	api      &MisskeyAPI = unsafe { nil }
	instance string
	renotes  bool
	replies  bool
}

// NoteSite is a site whose items() is note_items().
interface NoteSite {
	Site
mut:
	misskey() &Misskey
	// notes emits all relevant Note objects.
	notes(emit Emit) !
}

fn (mut x Misskey) misskey() &Misskey {
	return unsafe { &x }
}

fn (mut x Misskey) init() ! {
	x.api = new_api(mut x)
	x.instance = x.root.all_after_last('://')
	x.renotes = x.config('renotes', v(false)).truthy()
	x.replies = x.config('replies', v(true)).truthy()
}

// note_items is MisskeyExtractor.items().
fn note_items(mut s NoteSite) ! {
	mut x := s.misskey()
	s.notes(fn [mut x] (item Value) ! {
		note := if item.has('note') { item.at('note')! } else { item }
		files := note.at('files')!.or_(new_list())
		note.delete('files')
		renote := note.get('renote')
		if renote.truthy() {
			if !x.renotes {
				x.log.debug('Skipping ${note.at('id')!} (renote)')
				return
			}
			files.extend(renote.get('files'))
		}

		reply := note.get('reply')
		if reply.truthy() {
			if !x.replies {
				x.log.debug('Skipping ${note.at('id')!} (reply)')
				return
			}
			files.extend(reply.get('files'))
		}

		note.set('instance', x.instance)
		note.set('instance_remote', note.at('user', 'host')!)
		note.set('count', files.len())
		note.set('date', dt.parse_iso(note.at('createdAt')!))

		x.yield_directory(note)!
		for i, file in files.arr() {
			note.set('num', i + 1)
			file.set('date', dt.parse_iso(file.at('createdAt')!))
			note.set('file', file)
			url := file.at('url')!.str()
			x.yield_url(url, text.nameext_from_url(url, note))!
		}
	})!
}

fn make_note(type_ string, user Value, proxy_url string) Value {
	// extract real URL from potential proxy
	mut url := proxy_url
	path, sep, query := text.partition(url, '?')
	if sep != '' {
		url = text.parse_query(query).get('url').or_(v(path)).str()
	}

	_, _, name := text.rpartition(url, '/')
	return dict({
		'id':        v(type_)
		'user':      user
		'files':     v([
			dict({
				'id':        v(name.all_before('.')) // ID from URL
				'url':       v(url)
				'createdAt': v('')
			}),
		])
		'createdAt': v('')
	})
}

// MisskeyUser is for all images of a Misskey user.
struct MisskeyUser {
	Misskey
}

fn (mut x MisskeyUser) items() ! {
	base := '${x.root}/${x.group(-1)}/'
	x.dispatch_extractors([
		['MisskeyInfoExtractor', base + 'info'],
		['MisskeyAvatarExtractor', base + 'avatar'],
		['MisskeyBackgroundExtractor', base + 'banner'],
		['MisskeyNotesExtractor', base + 'notes'],
	], default: ['notes'])!
}

// MisskeyNotes is for a Misskey user's notes.
struct MisskeyNotes {
	Misskey
}

fn (mut x MisskeyNotes) items() ! {
	note_items(mut x)!
}

fn (mut x MisskeyNotes) notes(emit Emit) ! {
	x.api.users_notes(x.group(-1), emit)!
}

// MisskeyInfo is for a Misskey user's profile data.
struct MisskeyInfo {
	Misskey
}

fn (mut x MisskeyInfo) items() ! {
	user := x.api.user(x.group(-1))!
	x.yield_directory(user.copy())!
}

// MisskeyImage is for a Misskey user's avatar or banner image.
struct MisskeyImage {
	Misskey
	type_ string
	key   string // where the user's profile has the URL
}

fn (mut x MisskeyImage) items() ! {
	note_items(mut x)!
}

fn (mut x MisskeyImage) notes(emit Emit) ! {
	user := x.api.user(x.group(-1))!
	url := user.get(x.key)
	if url.truthy() {
		emit(make_note(x.type_, user, url.str()))!
	}
}

// MisskeyFollowing is for followed Misskey users.
struct MisskeyFollowing {
	Misskey
}

fn (mut x MisskeyFollowing) items() ! {
	x.api.users_following(x.group(-1), fn [mut x] (following Value) ! {
		user := following.at('followee')!
		mut url := '${x.root}/@${user.at('username')!}'
		host := user.at('host')!
		if !host.is_none() {
			url = '${url}@${host}'
		}
		user.set('_extractor', 'MisskeyUserExtractor')
		x.yield_queue(url, user)!
	})!
}

// MisskeyNote is for images from a Note.
struct MisskeyNote {
	Misskey
}

fn (mut x MisskeyNote) items() ! {
	note_items(mut x)!
}

fn (mut x MisskeyNote) notes(emit Emit) ! {
	emit(x.api.notes_show(x.group(-1))!)!
}

// MisskeyFavorite is for favorited notes.
struct MisskeyFavorite {
	Misskey
}

fn (mut x MisskeyFavorite) items() ! {
	note_items(mut x)!
}

fn (mut x MisskeyFavorite) notes(emit Emit) ! {
	x.api.i_favorites(emit)!
}

// MisskeyEmoji is for instance emojis.
struct MisskeyEmoji {
	Misskey
}

fn (mut x MisskeyEmoji) items() ! {
	emojis := x.api.emojis()!
	data := dict({
		'instance': v(x.instance)
		'count':    v(emojis.len())
	})

	for i, emoji in emojis.iter()! {
		data.set('num', i + 1)
		url := emoji.at('url')!.str()
		emoji.set('emoji_category', emoji.pop('category'))
		emoji.update(data)
		x.yield_directory(emoji)!
		x.yield_url(url, text.nameext_from_url(url, emoji))!
	}
}

// MisskeyAPI is an interface for the Misskey API.
//
// https://github.com/misskey-dev/misskey
// https://misskey-hub.net/en/docs/api/
// https://misskey-hub.net/docs/api/endpoints.html
@[heap]
struct MisskeyAPI {
	root         string
	access_token Value
mut:
	extractor &Misskey
}

fn new_api(mut x Misskey) &MisskeyAPI {
	return &MisskeyAPI{
		root:         x.root
		extractor:    x.misskey()
		access_token: x.config('access-token')
	}
}

fn (mut a MisskeyAPI) users_following(handle string, emit Emit) ! {
	a.pagination('/users/following', dict({
		'userId': a.userid(handle)!
	}), emit)!
}

fn (mut a MisskeyAPI) users_notes(handle string, emit Emit) ! {
	a.pagination('/users/notes', dict({
		'userId': a.userid(handle)!
	}), emit)!
}

// user is the user of a handle: '@NAME', '@NAME@HOST' or 'users/ID'.
fn (mut a MisskeyAPI) user(handle string) !Value {
	return a.extractor.cache('misskey.users_show-${handle}', fn [mut a, handle] () !Value {
		return a.users_show(handle)!
	})!
}

fn (mut a MisskeyAPI) userid(handle string) !Value {
	return if handle[0] == `@` { a.user(handle)!.at('id')! } else { v(handle[6..]) }
}

fn (mut a MisskeyAPI) users_show(handle string) !Value {
	data := new_dict()
	if handle[0] == `@` {
		name, _, host := text.partition(handle[1..], '@')
		data.set('username', name)
		data.set('host', if host != '' { v(host) } else { value.none_ })
	} else {
		data.set('userId', handle[6..])
	}
	return a.call('/users/show', data)!
}

fn (mut a MisskeyAPI) emojis() !Value {
	return a.call('/emojis', value.none_)!.get('emojis')
}

fn (mut a MisskeyAPI) notes_show(note_id string) !Value {
	return a.call('/notes/show', dict({
		'noteId': v(note_id)
	}))!
}

fn (mut a MisskeyAPI) i_favorites(emit Emit) ! {
	if !a.access_token.truthy() {
		return exception.authentication()
	}
	a.pagination('/i/favorites', dict({
		'i': a.access_token
	}), emit)!
}

fn (mut a MisskeyAPI) call(endpoint string, data Value) !Value {
	return a.extractor.request_json('${a.root}/api${endpoint}',
		method: if data.is_none() { 'GET' } else { 'POST' }
		json:   data
	)!
}

fn (mut a MisskeyAPI) pagination(endpoint string, data Value, emit Emit) ! {
	mut extr := a.extractor
	data.set('limit', 100)
	data.set('withRenotes', extr.renotes)
	data.set('withFiles', !extr.config('text-posts').truthy())

	date_min, date_max := extr.get_date_min_max(value.none_, value.none_)
	order := extr.config('order-posts')
	mut key := 'untilId'
	mut date_stop := value.none_
	if order.truthy() && order.idx(0)!.str() in ['a', 'r'] {
		key = 'sinceId'
		data.set('sinceDate', if date_min.is_none() { v(1) } else { milliseconds(date_min) })
		date_stop = date_max
	} else {
		if !date_min.is_none() {
			data.set('sinceDate', milliseconds(date_min))
			if date_max.is_none() {
				// ensure notes are returned in descending order
				data.set('untilDate', (i64(dt.time()) + 1000) * 1000)
			}
		}
		if !date_max.is_none() {
			data.set('untilDate', milliseconds(date_max))
		}
	}

	for {
		notes := a.call(endpoint, data)!
		if !notes.truthy() {
			return
		}
		if !date_stop.is_none() && created_after(notes.idx(-1)!, date_stop)! {
			for idx, note in notes.arr() {
				if created_after(note, date_stop)! {
					for wanted in notes.arr()[..idx] {
						emit(wanted)!
					}
					return
				}
			}
		}
		for note in notes.arr() {
			emit(note)!
		}

		data.set(key, notes.idx(-1)!.at('id')!)
	}
}

fn created_after(note Value, date Value) !bool {
	return dt.to_ts(dt.parse_iso(note.at('createdAt')!)) > date.f64()
}

// milliseconds is a timestamp of the options, in seconds, as the API wants it.
fn milliseconds(ts Value) Value {
	return if ts.is_float() { v(ts.f64() * 1000) } else { v(ts.int() * 1000) }
}
