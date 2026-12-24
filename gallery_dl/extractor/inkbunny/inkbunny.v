// Copyright 2020-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://inkbunny.net/
module inkbunny

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Extractor, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?inkbunny\.net'

// site is what the classes have in common.
const site = Class{
	category:      'inkbunny'
	directory_fmt: ['{category}', '{username!l}']
	filename_fmt:  '{submission_id} {file_id} {title}.{extension}'
	archive_fmt:   '{file_id}'
	root:          'https://inkbunny.net'
}

pub const classes = [
	Class{
		...site
		name:        'InkbunnyUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?!s/)(gallery/|scraps/)?(\w+)(?:$|[/?#])'
		example:     'https://inkbunny.net/USER'
		new:         fn () Site {
			return &InkbunnyUser{}
		}
	},
	Class{
		...site
		name:        'InkbunnyPoolExtractor'
		subcategory: 'pool'
		pattern:     base_pattern + r'/(?:poolview_process\.php\?pool_id=(\d+)|submissionsviewall\.php\?((?:[^#]+&)?mode=pool(?:&[^#]+)?))'
		example:     'https://inkbunny.net/poolview_process.php?pool_id=12345'
		new:         fn () Site {
			return &InkbunnyPool{}
		}
	},
	Class{
		...site
		name:          'InkbunnyFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{favs_username!l}', 'Favorites']
		pattern:       base_pattern + r'/(?:userfavorites_process\.php\?favs_user_id=(\d+)|submissionsviewall\.php\?((?:[^#]+&)?mode=userfavs(?:&[^#]+)?))'
		example:       'https://inkbunny.net/userfavorites_process.php?favs_user_id=12345'
		new:           fn () Site {
			return &InkbunnyFavorite{}
		}
	},
	Class{
		...site
		name:        'InkbunnyUnreadExtractor'
		subcategory: 'unread'
		pattern:     base_pattern + r'/submissionsviewall\.php\?((?:[^#]+&)?mode=unreadsubs(?:&[^#]+)?)'
		example:     'https://inkbunny.net/submissionsviewall.php?text=&mode=unreadsubs&type='
		new:         fn () Site {
			return &InkbunnyUnread{}
		}
	},
	Class{
		...site
		name:        'InkbunnySearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/submissionsviewall\.php\?((?:[^#]+&)?mode=search(?:&[^#]+)?)'
		example:     'https://inkbunny.net/submissionsviewall.php?text=TAG&mode=search&type='
		new:         fn () Site {
			return &InkbunnySearch{}
		}
	},
	Class{
		...site
		name:        'InkbunnyFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + r'/(?:watchlist_process\.php\?mode=watching&user_id=(\d+)|usersviewall\.php\?((?:[^#]+&)?mode=watching(?:&[^#]+)?))'
		example:     'https://inkbunny.net/watchlist_process.php?mode=watching&user_id=12345'
		new:         fn () Site {
			return &InkbunnyFollowing{}
		}
	},
	Class{
		...site
		name:        'InkbunnyPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/s/(\d+)'
		example:     'https://inkbunny.net/s/12345'
		new:         fn () Site {
			return &InkbunnyPost{}
		}
	},
]

// Inkbunny is the base of the inkbunny extractors.
struct Inkbunny {
	extractor.Extractor
mut:
	api &InkbunnyAPI = unsafe { nil }
}

// PostSite is a site whose items() is post_items().
interface PostSite {
	Site
mut:
	inkbunny() &Inkbunny
	metadata() !Value
	posts(emit Emit) !
}

fn (mut x Inkbunny) inkbunny() &Inkbunny {
	return unsafe { &x }
}

fn (mut x Inkbunny) init() ! {
	x.api = &InkbunnyAPI{
		extractor: x.base()
	}
}

const to_bool = ['deleted', 'favorite', 'friends_only', 'guest_block', 'hidden', 'public', 'scraps']

// post_items is InkbunnyExtractor.items().
fn post_items(mut s PostSite) ! {
	mut x := s.inkbunny()
	x.api.authenticate(false)!
	metadata := s.metadata()!

	s.posts(fn [mut x, metadata] (post Value) ! {
		if post.is_none() {
			return value.new_error('AttributeError', "'NoneType' object has no attribute 'update'")
		}
		post.update(metadata)
		post.set('date', parse_date(post.at('create_datetime')!)!)
		tags := new_list()
		for kw in post.at('keywords')!.iter()! {
			tags.push(kw.at('keyword_name')!)
		}
		post.set('tags', tags)
		ratings := new_list()
		for r in post.at('ratings')!.iter()! {
			ratings.push(r.at('name')!)
		}
		post.set('ratings', ratings)
		files := post.at('files')!

		for key in to_bool {
			if post.has(key) {
				post.set(key, post.at(key)! == v('t'))
			}
		}

		post.delete('keywords')
		post.delete('files')

		x.yield_directory(post)!
		for i, file in files.iter()! {
			post.set('num', i + 1)
			post.update(file)
			post.set('deleted', file.at('deleted')! == v('t'))
			post.set('date', parse_date(file.at('create_datetime')!)!)
			text.nameext_from_url(file.at('file_name')!.str(), post)

			mut url := file.at('file_url_full')!.to_str()!
			if url.contains('/private_files/') {
				url += '?sid=' + x.api.session_id
			}
			x.yield_url(url, post)!
		}
	})!
}

// parse_date is self.parse_datetime_iso(date[:19]).
fn parse_date(date Value) !value.DateTime {
	if !date.is_str() {
		return value.new_error('TypeError', "'${date.type_name()}' object is not subscriptable")
	}
	return dt.parse_iso(value.slice(date.s, 0, 19))
}

fn (mut x Inkbunny) metadata() !Value {
	return new_dict()
}

// is_unread tells whether to look for unread submissions only.
fn is_unread(orderby Value) !bool {
	return orderby.truthy() && orderby.as_str('startswith')!.starts_with('unread_')
}

// InkbunnyUser is for inkbunny user profiles.
struct InkbunnyUser {
	Inkbunny
mut:
	user   string
	scraps Value
}

fn (mut x InkbunnyUser) setup() ! {
	kind := x.group(0)
	x.user = x.group(1)
	if kind == '' {
		x.scraps = value.none_
	} else if kind[0] == `g` {
		x.set_category(x.cls.category, 'gallery')
		x.scraps = v('no')
	} else {
		x.set_category(x.cls.category, 'scraps')
		x.scraps = v('only')
	}
}

fn (mut x InkbunnyUser) items() ! {
	post_items(mut x)!
}

fn (mut x InkbunnyUser) posts(emit Emit) ! {
	orderby := x.config('orderby')
	params := value.dict({
		'username': v(x.user)
		'scraps':   x.scraps
		'orderby':  orderby
	})
	if is_unread(orderby)! {
		params.set('unread_submissions', 'yes')
	}
	x.api.search(params, emit)!
}

// InkbunnyPool is for inkbunny pools.
struct InkbunnyPool {
	Inkbunny
mut:
	pool_id Value
	orderby Value
}

fn (mut x InkbunnyPool) setup() ! {
	if x.group(0) != '' {
		x.pool_id = v(x.group(0))
		x.orderby = v('pool_order')
	} else {
		params := text.parse_query(x.group(1))
		x.pool_id = params.get('pool_id')
		x.orderby = params.get_or('orderby', 'pool_order')
	}
}

fn (mut x InkbunnyPool) items() ! {
	post_items(mut x)!
}

fn (mut x InkbunnyPool) metadata() !Value {
	return value.dict({
		'pool_id': x.pool_id
	})
}

fn (mut x InkbunnyPool) posts(emit Emit) ! {
	params := value.dict({
		'pool_id': x.pool_id
		'orderby': x.orderby
	})
	x.api.search(params, emit)!
}

// InkbunnyFavorite is for inkbunny user favorites.
struct InkbunnyFavorite {
	Inkbunny
mut:
	user_id Value
	orderby Value
}

fn (mut x InkbunnyFavorite) setup() ! {
	if x.group(0) != '' {
		x.user_id = v(x.group(0))
		x.orderby = x.config('orderby', v('fav_datetime'))
	} else {
		params := text.parse_query(x.group(1))
		x.user_id = params.get('user_id')
		x.orderby = params.get_or('orderby', 'fav_datetime')
	}
}

fn (mut x InkbunnyFavorite) items() ! {
	post_items(mut x)!
}

fn (mut x InkbunnyFavorite) metadata() !Value {
	// Lookup fav user ID as username
	url := '${x.root}/userfavorites_process.php?favs_user_id=${x.user_id}'
	page := x.request(url)!.text()
	user_link := text.extr(page, '<a rel="author"', '</a>')
	favs_username := text.extr(user_link, 'href="/', '"')

	return value.dict({
		'favs_user_id':  x.user_id
		'favs_username': v(favs_username)
	})
}

fn (mut x InkbunnyFavorite) posts(emit Emit) ! {
	params := value.dict({
		'favs_user_id': x.user_id
		'orderby':      x.orderby
	})
	if is_unread(x.orderby)! {
		params.set('unread_submissions', 'yes')
	}
	x.api.search(params, emit)!
}

// InkbunnyUnread is for unread inkbunny submissions.
struct InkbunnyUnread {
	Inkbunny
mut:
	params Value
}

fn (mut x InkbunnyUnread) setup() ! {
	x.params = text.parse_query(x.group(0))
}

fn (mut x InkbunnyUnread) items() ! {
	post_items(mut x)!
}

fn (mut x InkbunnyUnread) posts(emit Emit) ! {
	params := x.params.copy()
	params.delete('rid')
	params.delete('mode')
	params.set('unread_submissions', 'yes')
	x.api.search(params, emit)!
}

// InkbunnySearch is for inkbunny search results.
struct InkbunnySearch {
	Inkbunny
mut:
	params Value
}

fn (mut x InkbunnySearch) setup() ! {
	x.params = text.parse_query(x.group(0))
}

fn (mut x InkbunnySearch) items() ! {
	post_items(mut x)!
}

fn (mut x InkbunnySearch) metadata() !Value {
	return value.dict({
		'search': x.params
	})
}

fn (mut x InkbunnySearch) posts(emit Emit) ! {
	params := x.params.copy()

	params.delete('rid')
	params.set('string_join_type', params.pop('stringtype'))
	params.set('dayslimit', params.pop('days'))
	params.set('username', params.pop('artist'))

	favsby := params.pop('favsby')
	if favsby.truthy() {
		// get user_id from user profile
		url := '${x.root}/${favsby}'
		page := x.request(url)!.text()
		user_id := text.extr(page, '?user_id=', "'")
		params.set('favs_user_id', user_id.all_before('&'))
	}

	x.api.search(params, emit)!
}

// InkbunnyFollowing is for inkbunny user watches.
struct InkbunnyFollowing {
	Inkbunny
mut:
	user_id Value
}

fn (mut x InkbunnyFollowing) setup() ! {
	x.user_id = if x.group(0) != '' {
		v(x.group(0))
	} else {
		text.parse_query(x.group(1)).get('user_id')
	}
}

fn (mut x InkbunnyFollowing) items() ! {
	response := x.request(x.root + '/watchlist_process.php',
		params: value.dict({
			'mode':    v('watching')
			'user_id': x.user_id
		})
	)!
	url, _, query := text.partition(response.url, '?')
	mut page := response.text()

	params := text.parse_query(query)
	mut num := text.parse_int(params.get('page'), 1)
	params.set('page', num)
	data := value.dict({
		'_extractor': v('InkbunnyUserExtractor')
	})

	for {
		start := page.index('id="changethumboriginal_form"') or {
			return value.new_error('ValueError', 'substring not found')
		}
		for user in text.extract_iter(page, '<a class="widget_userNameSmall" href="', '"', start) {
			x.yield_queue(x.root + user, data)!
		}

		if !page.contains("<a title='next page' ") {
			return
		}
		num++
		params.set('page', num)
		page = x.request(url, params: params)!.text()
	}
}

// InkbunnyPost is for individual Inkbunny posts.
struct InkbunnyPost {
	Inkbunny
mut:
	submission_id string
}

fn (mut x InkbunnyPost) setup() ! {
	x.submission_id = x.group(0)
}

fn (mut x InkbunnyPost) items() ! {
	post_items(mut x)!
}

fn (mut x InkbunnyPost) posts(emit Emit) ! {
	submissions := x.api.detail([
		value.dict({
			'submission_id': v(x.submission_id)
		}),
	])!
	if submissions[0].is_none() {
		return exception.not_found('submission')
	}
	for post in submissions {
		emit(post)!
	}
}

// InkbunnyAPI is an interface for the Inkunny API
//
// Ref: https://wiki.inkbunny.net/wiki/API
@[heap]
struct InkbunnyAPI {
mut:
	extractor  &Extractor
	session_id string
}

// detail gets full details about submissions with the given IDs: None for those that there are not.
fn (mut a InkbunnyAPI) detail(submissions []Value) ![]Value {
	mut ids := map[string]int{}
	for idx, sub in submissions {
		submission_id := sub.at('submission_id')!
		if !submission_id.is_str() {
			return value.new_error('TypeError',
				'sequence item ${idx}: expected str instance, ${submission_id.type_name()} found')
		}
		ids[submission_id.s] = idx
	}
	params := value.dict({
		'submission_ids':   v(ids.keys().join(','))
		'show_description': v('yes')
		'show_pools':       v('yes')
	})

	mut details := []Value{len: ids.len, init: value.none_}
	for sub in a.call('submissions', params)!.at('submissions')!.iter()! {
		submission_id := sub.at('submission_id')!
		idx := ids[submission_id.str()] or {
			return value.new_error('KeyError', submission_id.repr())
		}
		if idx >= details.len {
			return value.new_error('IndexError', 'list assignment index out of range')
		}
		details[idx] = sub
	}
	return details
}

// search performs a search.
fn (mut a InkbunnyAPI) search(params Value, emit Emit) ! {
	a.pagination_search(params, emit)!
}

@[params]
struct AllowedRatings {
	nudity          bool = true
	sexual          bool = true
	violence        bool = true
	strong_violence bool = true
}

// set_allowed_ratings changes the allowed submission ratings.
fn (mut a InkbunnyAPI) set_allowed_ratings(r AllowedRatings) ! {
	params := value.dict({
		'tag[2]': v(yes_no(r.nudity))
		'tag[3]': v(yes_no(r.violence))
		'tag[4]': v(yes_no(r.sexual))
		'tag[5]': v(yes_no(r.strong_violence))
	})
	a.call('userrating', params)!
}

fn yes_no(b bool) string {
	return if b { 'yes' } else { 'no' }
}

fn (mut a InkbunnyAPI) authenticate(invalidate bool) ! {
	mut extr := a.extractor
	name, password := extr.get_auth_info()!
	username := if name == '' { 'guest' } else { name }
	key := 'inkbunny._authenticate_impl-${username}'
	if invalidate {
		extr.cache_update(key, value.none_)
	}

	a.session_id = extr.cache(key, fn [mut a, username, name, password] () !Value {
		return a.authenticate_impl(username, if name == '' { '' } else { password.str() })!
	}, exp: 365 * 86400, mem: false)!.str()

	if username == 'guest' {
		a.set_allowed_ratings()!
	}
}

fn (mut a InkbunnyAPI) authenticate_impl(username string, password string) !Value {
	mut extr := a.extractor
	extr.log.info('Logging in as ${username}')

	url := extr.root + '/api_login.php'
	data := extr.request_json(url,
		method: 'POST'
		data:   value.dict({
			'username': v(username)
			'password': v(password)
		})
	)!

	if !data.has('sid') {
		message := data.get('error_message')
		return exception.authentication(if message.truthy() { message.str() } else { '' })
	}
	return data.at('sid')!
}

fn (mut a InkbunnyAPI) call(endpoint string, params Value) !Value {
	mut extr := a.extractor
	url := '${extr.root}/api_${endpoint}.php'

	for {
		params.set('sid', a.session_id)
		data := extr.request_json(url, params: params)!

		if !data.has('error_code') {
			return data
		}

		match data.at('error_code')!.str() {
			'2' {
				// "Invalid Session ID sent as variable 'sid'"
				a.authenticate(true)!
			}
			'4' {
				// "No results found for Results ID sent as variable 'rid'"
				// -> continue without 'rid'
				extr.log.debug("'rid' expired")
				params.at('rid')! // a KeyError without it
				params.delete('rid')
			}
			else {
				return exception.abort(data.get('error_message').or_(value.none_).str())
			}
		}
	}
	return value.none_
}

fn (mut a InkbunnyAPI) pagination_search(params Value, emit Emit) ! {
	mut page := 1
	params.set('page', page)
	params.set('get_rid', 'yes')
	params.set('submission_ids_only', 'yes')

	for {
		data := a.call('search', params)!
		submissions := data.at('submissions')!
		if !submissions.truthy() {
			return
		}

		for post in a.detail(submissions.iter()!)! {
			emit(post)!
		}

		if data.at('page')!.compare(data.at('pages_count')!)! >= 0 {
			return
		}
		if params.has('get_rid') {
			params.delete('get_rid')
			params.set('rid', data.at('rid')!)
		}
		page++
		params.set('page', page)
	}
}
