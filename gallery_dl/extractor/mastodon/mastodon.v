// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Mastodon instances
module mastodon

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.value { Emit, Value, dict, new_list, v }

const family = extractor.new_family('mastodon', [
	Instance{
		category: 'mastodon.social'
		root:     'https://mastodon.social'
		pattern:  r'mastodon\.social'
		info:     dict({
			'client-id':     v('dBSHdpsnOUZgxOnjKSQrWEPakO3ctM7HmsyoOd4FcRo')
			'client-secret': v('DdrODTHs_XoeOsNVXnILTMabtdpWrWOAtrmw91wU1zI')
		})
	},
	Instance{
		category: 'mastodon.art'
		root:     'https://mastodon.art'
		pattern:  r'mastodon\.art'
		info:     dict({
			'client-id':     v('pLZ57rlS2GRaDCZBcl7dWAYUuPtqXPU3pXIZO2FPcNQ')
			'client-secret': v('m1bANc_yx1nxpU7amu_AkyzQepbuJ3aiUAxoepussb4')
		})
	},
	Instance{
		category: 'pawoo'
		root:     'https://pawoo.net'
		pattern:  r'pawoo\.net'
		info:     dict({
			'client-id':     v('978a25f843ec01e53d09be2c290cd75c782bc3b7fdbd7ea4164b9f3c3780c8ff')
			'client-secret': v('9208e3d4a7997032cf4f1b0e12e5df388428ef1fadb446dcfeb4f5ed6872d97b')
		})
	},
	Instance{
		category: 'baraag'
		root:     'https://baraag.net'
		pattern:  r'baraag\.net'
		info:     dict({
			'client-id':     v('czxx2qilLElYHQ_sm-lO8yXuGwOHxLX9RYYaD0-nq1o')
			'client-secret': v('haMaFdMBgK_-BIxufakmI2gFgkYjqmgXGEO2tB-R2xY')
		})
	},
	Instance{
		category: 'aethy'
		root:     'https://aethy.com'
		pattern:  r'aethy\.com'
		info:     dict({
			'client-id':     v('7usJCzmRTVm37KGDkyJhhmvx-iJrv4oShZLdE_5udHs')
			'client-secret': v('f29ef4f54vKFt0BxSceL7DEoE3xu-yQGUQ9RXE4DJ4g')
		})
	},
])

// base_pattern is what follows the domain in the patterns of all classes.
const base_pattern = '(?:/web)?'

// site is what the classes have in common.
const site = Class{
	basecategory:  'mastodon'
	directory_fmt: ['mastodon', '{instance}', '{account[username]}']
	filename_fmt:  '{category}_{id}_{media[id]}.{extension}'
	archive_fmt:   '{media[id]}'
	family:        family
}

pub const classes = [
	Class{
		...site
		name:        'MastodonUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?:@|users/)([^/?#]+)(?:/media)?/?\$'
		example:     'https://mastodon.social/@USER'
		new:         fn () Site {
			return &MastodonUser{}
		}
	},
	Class{
		...site
		name:        'MastodonBookmarkExtractor'
		subcategory: 'bookmark'
		pattern:     base_pattern + '/bookmarks'
		example:     'https://mastodon.social/bookmarks'
		new:         fn () Site {
			return &MastodonBookmark{}
		}
	},
	Class{
		...site
		name:        'MastodonFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     base_pattern + '/favourites'
		example:     'https://mastodon.social/favourites'
		new:         fn () Site {
			return &MastodonFavorite{}
		}
	},
	Class{
		...site
		name:        'MastodonListExtractor'
		subcategory: 'list'
		pattern:     base_pattern + r'/lists/(\w+)'
		example:     'https://mastodon.social/lists/12345'
		new:         fn () Site {
			return &MastodonList{}
		}
	},
	Class{
		...site
		name:        'MastodonHashtagExtractor'
		subcategory: 'hashtag'
		pattern:     base_pattern + r'/tags/(\w+)'
		example:     'https://mastodon.social/tags/NAME'
		new:         fn () Site {
			return &MastodonHashtag{}
		}
	},
	Class{
		...site
		name:        'MastodonFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/(?:@|users/)([^/?#]+)/following'
		example:     'https://mastodon.social/@USER/following'
		new:         fn () Site {
			return &MastodonFollowing{}
		}
	},
	Class{
		...site
		name:        'MastodonStatusExtractor'
		subcategory: 'status'
		pattern:     base_pattern + '/(?:@[^/?#]+|(?:users/[^/?#]+/)?(?:statuses|notice|objects()))/(?!following)([^/?#]+)'
		example:     'https://mastodon.social/@USER/12345'
		new:         fn () Site {
			return &MastodonStatus{}
		}
	},
]

// Mastodon is the base of the mastodon extractors.
struct Mastodon {
	extractor.Extractor
mut:
	item          string
	instance      string
	reblogs       bool
	replies       bool
	cards         bool
	moved_checked bool // whether check_moved() has seen an account
}

// StatusSite is a site whose items() is status_items().
interface StatusSite {
	Site
mut:
	mastodon() &Mastodon
	// statuses emits all relevant Status objects.
	statuses(emit Emit) !
}

fn (mut x Mastodon) mastodon() &Mastodon {
	return unsafe { &x }
}

fn (mut x Mastodon) setup() ! {
	x.item = x.group(-1)
}

fn (mut x Mastodon) init() ! {
	x.instance = x.root.all_after('://')
	x.reblogs = x.config('reblogs', v(false)).truthy()
	x.replies = x.config('replies', v(true)).truthy()
	x.cards = x.config('cards', v(false)).truthy()
}

// status_items is MastodonExtractor.items().
fn status_items(mut s StatusSite) ! {
	mut x := s.mastodon()
	s.statuses(fn [mut x] (status Value) ! {
		if !x.moved_checked {
			x.check_moved(status.at('account')!)!
		}
		if !x.reblogs && status.at('reblog')!.truthy() {
			x.log.debug('Skipping ${status.at('id')!} (reblog)')
			return
		}
		if !x.replies && status.at('in_reply_to_id')!.truthy() {
			x.log.debug('Skipping ${status.at('id')!} (reply)')
			return
		}

		attachments := status.at('media_attachments')!
		status.delete('media_attachments')

		reblog := status.at('reblog')!
		if reblog.truthy() {
			attachments.extend(reblog.at('media_attachments')!)
		}

		if x.cards {
			card := status.get('card')
			url := card.get('image')
			if url.truthy() {
				card.set('weburl', card.get('url'))
				card.set('url', url)
				card.set('id', 'card' + url.str().split('/')#[6..-2].join('').trim_left('0'))
				attachments.push(card)
			}
		}

		status.set('instance', x.instance)
		acct := status.at('account', 'acct')!.str()
		status.set('instance_remote', if acct.contains('@') {
			v(acct.all_after_last('@'))
		} else {
			value.none_
		})

		status.set('count', attachments.len())
		tags := new_list()
		for tag in status.at('tags')!.iter()! {
			tags.push(tag.at('name')!)
		}
		status.set('tags', tags)
		status.set('date', dt.parse_iso(value.slice(status.at('created_at')!.str(), 0, 19)))

		x.yield_directory(status)!
		for i, media in attachments.arr() {
			status.set('num', i + 1)
			status.set('media', media)
			url := media.at('url')!.str()
			x.yield_url(url, text.nameext_from_url(url, status))!
		}
	})!
}

fn (mut x Mastodon) check_moved(account Value) ! {
	x.moved_checked = true
	// Certain fediverse software (such as Iceshrimp and Sharkey) have a
	// null account "moved" field instead of not having it outright.
	// To handle this, check if the "moved" value is truthy instead
	// if only it exists.
	moved := account.get('moved')
	if moved.truthy() {
		x.log.warning("Account '${account.at('acct')!}' moved to '${moved.at('acct')!}'")
	}
}

// MastodonUser is for all images of an account/user.
struct MastodonUser {
	Mastodon
}

fn (mut x MastodonUser) items() ! {
	status_items(mut x)!
}

fn (mut x MastodonUser) statuses(emit Emit) ! {
	mut api := x.api()!

	account_id := api.account_id_by_username(x.item)!
	only_media := !x.reblogs && !x.cards && !x.config('text-posts', v(false)).truthy()
	api.account_statuses(account_id, only_media, !x.replies, emit)!
}

// MastodonBookmark is for mastodon bookmarks.
struct MastodonBookmark {
	Mastodon
}

fn (mut x MastodonBookmark) items() ! {
	status_items(mut x)!
}

fn (mut x MastodonBookmark) statuses(emit Emit) ! {
	mut api := x.api()!
	api.account_bookmarks(emit)!
}

// MastodonFavorite is for mastodon favorites.
struct MastodonFavorite {
	Mastodon
}

fn (mut x MastodonFavorite) items() ! {
	status_items(mut x)!
}

fn (mut x MastodonFavorite) statuses(emit Emit) ! {
	mut api := x.api()!
	api.account_favorites(emit)!
}

// MastodonList is for mastodon lists.
struct MastodonList {
	Mastodon
}

fn (mut x MastodonList) items() ! {
	status_items(mut x)!
}

fn (mut x MastodonList) statuses(emit Emit) ! {
	mut api := x.api()!
	api.timelines_list(x.item, emit)!
}

// MastodonHashtag is for mastodon hashtags.
struct MastodonHashtag {
	Mastodon
}

fn (mut x MastodonHashtag) items() ! {
	status_items(mut x)!
}

fn (mut x MastodonHashtag) statuses(emit Emit) ! {
	mut api := x.api()!
	api.timelines_tag(x.item, emit)!
}

// MastodonFollowing is for followed mastodon users.
struct MastodonFollowing {
	Mastodon
}

fn (mut x MastodonFollowing) items() ! {
	mut api := x.api()!
	account_id := api.account_id_by_username(x.item)!

	api.account_following(account_id, fn [mut x] (account Value) ! {
		account.set('_extractor', 'MastodonUserExtractor')
		x.yield_queue(account.at('url')!.str(), account)!
	})!
}

// MastodonStatus is for images from a status.
struct MastodonStatus {
	Mastodon
}

fn (mut x MastodonStatus) items() ! {
	status_items(mut x)!
}

fn (mut x MastodonStatus) statuses(emit Emit) ! {
	if x.has_group(-2) {
		url := '${x.root}/objects/${x.item}'
		location := x.request_location(url)!
		x.item = location.all_after_last('/')
	}
	mut api := x.api()!
	emit(api.status(x.item)!)!
}

// MastodonAPI is a minimal interface for the Mastodon API.
//
// https://docs.joinmastodon.org/
// https://github.com/tootsuite/mastodon
@[heap]
struct MastodonAPI {
	root    string
	headers map[string]string
mut:
	extractor &Mastodon
}

fn (mut x Mastodon) api() !&MastodonAPI {
	mut access_token := x.config('access-token')
	if access_token.is_none() || (access_token.is_str() && access_token.s == 'cache') {
		access_token = x.cache('mastodon._access_token_cache-${x.instance}', access_token_cache,
			mem: false
		)!
	}
	if !access_token.truthy() {
		access_token = x.config_instance('access-token')
	}

	mut headers := map[string]string{}
	if access_token.truthy() {
		headers['Authorization'] = 'Bearer ${access_token}'
	}
	return &MastodonAPI{
		root:      x.root
		extractor: x.mastodon()
		headers:   headers
	}
}

fn (mut a MastodonAPI) account_id_by_username(username string) !string {
	if username.starts_with('id:') {
		return username[3..]
	}

	if account := a.account_lookup(username) {
		if id := account.at('id') {
			return id.str()
		}
	}
	// fall back to account search

	handle := if username.contains('@') {
		'@' + username
	} else {
		'@${username}@${a.extractor.instance}'
	}

	for account in a.account_search(handle, 1)!.arr() {
		if account.at('acct')! == v(username) {
			a.extractor.check_moved(account)!
			return account.at('id')!.str()
		}
	}
	return exception.not_found('account')
}

// account_bookmarks: Statuses the user has bookmarked
fn (mut a MastodonAPI) account_bookmarks(emit Emit) ! {
	a.pagination('/v1/bookmarks', value.none_, emit)!
}

// account_favorites: Statuses the user has favourited
fn (mut a MastodonAPI) account_favorites(emit Emit) ! {
	a.pagination('/v1/favourites', value.none_, emit)!
}

// account_following: Accounts which the given account is following
fn (mut a MastodonAPI) account_following(account_id string, emit Emit) ! {
	a.pagination('/v1/accounts/${account_id}/following', value.none_, emit)!
}

// account_lookup: Quickly lookup a username to see if it is available
fn (mut a MastodonAPI) account_lookup(username string) !Value {
	return a.call('/v1/accounts/lookup', dict({
		'acct': v(username)
	}))!.json()!
}

// account_search: Search for matching accounts by username or display name
fn (mut a MastodonAPI) account_search(query string, limit int) !Value {
	return a.call('/v1/accounts/search', dict({
		'q':     v(query)
		'limit': v(limit)
	}))!.json()!
}

// account_statuses: Statuses posted to the given account
fn (mut a MastodonAPI) account_statuses(account_id string, only_media bool, exclude_replies bool, emit Emit) ! {
	a.pagination('/v1/accounts/${account_id}/statuses', dict({
		'only_media':      v(only_media.str())
		'exclude_replies': v(exclude_replies.str())
	}), emit)!
}

// status: Obtain information about a status
fn (mut a MastodonAPI) status(status_id string) !Value {
	return a.call('/v1/statuses/' + status_id, value.none_)!.json()!
}

// timelines_list: View statuses in the given list timeline
fn (mut a MastodonAPI) timelines_list(list_id string, emit Emit) ! {
	a.pagination('/v1/timelines/list/' + list_id, value.none_, emit)!
}

// timelines_tag: View public statuses containing the given hashtag
fn (mut a MastodonAPI) timelines_tag(hashtag string, emit Emit) ! {
	a.pagination('/v1/timelines/tag/' + hashtag, value.none_, emit)!
}

fn (mut a MastodonAPI) call(endpoint string, params Value) !&http.Response {
	url := if endpoint.starts_with('http') { endpoint } else { a.root + '/api' + endpoint }

	for {
		response := a.extractor.request(url, params: params, headers: a.headers, fatal: .none_)!
		code := response.status

		if code < 400 {
			return response
		}
		if code == 401 {
			return exception.abort("Invalid or missing access token.\nRun 'gallery-dl oauth:mastodon:${a.extractor.instance}' to obtain one.")
		}
		if code == 404 {
			return exception.not_found('')
		}
		if code == 429 {
			reset := response.headers.get('x-ratelimit-reset') or {
				return value.new_error('KeyError', "'x-ratelimit-reset'")
			}
			a.extractor.wait(until: v(dt.parse_iso(reset)))!
			continue
		}
		message := response.json()!.get('error')
		return exception.abort(message.or_(value.none_).str())
	}
	return error('unreachable')
}

fn (mut a MastodonAPI) pagination(endpoint string, first_params Value, emit Emit) ! {
	mut url := endpoint
	mut params := first_params
	for url != '' {
		response := a.call(url, params)!
		for item in response.json()!.arr() {
			emit(item)!
		}

		links := response.links()
		if 'next' !in links {
			return
		}
		url = links['next']['url']
		params = value.none_
	}
}

// access_token_cache has the token that 'gallery-dl oauth:mastodon:INSTANCE' got.
fn access_token_cache() !Value {
	return value.none_
}
