// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module mangadex

import gallery_dl.exception
import gallery_dl.extractor { Extractor }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

// MangadexAPI is an interface for the MangaDex API v5
//
// https://api.mangadex.org/docs/
@[heap]
struct MangadexAPI {
mut:
	x             &Extractor
	root          string
	headers_auth  map[string]string
	username      string
	password      util.Secret
	client_id     Value
	client_secret Value
}

fn new_api(mut x Extractor) !&MangadexAPI {
	username, password := x.get_auth_info()!
	server := x.config('api-server')
	return &MangadexAPI{
		x:             x
		username:      username
		password:      password
		client_id:     if username == '' { value.none_ } else { x.config('client-id') }
		client_secret: if username == '' { value.none_ } else { x.config('client-secret') }
		root:          if server.is_none() {
			'https://api.mangadex.org'
		} else {
			text.ensure_http_scheme(server.str()).trim_right('/')
		}
	}
}

fn (mut a MangadexAPI) athome_server(uuid string) !Value {
	return a.call('/at-home/server/' + uuid, value.none_, false)!
}

fn (mut a MangadexAPI) author(uuid string, manga bool) !Value {
	params := if manga {
		value.dict({
			'includes[]': v(['manga'])
		})
	} else {
		value.none_
	}
	return a.call('/author/' + uuid, params, false)!.at('data')!
}

fn (mut a MangadexAPI) chapter(uuid string) !Value {
	params := value.dict({
		'includes[]': v(['scanlation_group', 'user'])
	})
	return a.call('/chapter/' + uuid, params, false)!.at('data')!
}

fn (mut a MangadexAPI) covers_manga(uuid string, emit Emit) ! {
	params := value.dict({
		'manga[]': v(uuid)
	})
	a.pagination_covers('/cover', params, false, emit)!
}

fn (mut a MangadexAPI) list(uuid string) !Value {
	return a.call('/list/' + uuid, value.none_, true)!.at('data')!
}

fn (mut a MangadexAPI) list_feed(uuid string, emit Emit) ! {
	a.pagination_chapters('/list/${uuid}/feed', value.none_, true, emit)!
}

fn (mut a MangadexAPI) manga(uuid string) !Value {
	params := value.dict({
		'includes[]': v(['artist', 'author'])
	})
	return a.call('/manga/' + uuid, params, false)!.at('data')!
}

fn (mut a MangadexAPI) manga_author(uuid_author string, emit Emit) ! {
	params := value.dict({
		'authorOrArtist': v(uuid_author)
	})
	a.pagination_manga('/manga', params, false, emit)!
}

fn (mut a MangadexAPI) manga_feed(uuid string, emit Emit) ! {
	order := a.order()
	params := value.dict({
		'order[volume]':  v(order)
		'order[chapter]': v(order)
	})
	a.pagination_chapters('/manga/${uuid}/feed', params, false, emit)!
}

fn (mut a MangadexAPI) user_follows_manga(emit Emit) ! {
	params := value.dict({
		'contentRating': value.none_
	})
	a.pagination_manga('/user/follows/manga', params, true, emit)!
}

fn (mut a MangadexAPI) user_follows_manga_feed(emit Emit) ! {
	params := value.dict({
		'order[publishAt]': v('desc')
	})
	a.pagination_chapters('/user/follows/manga/feed', params, true, emit)!
}

fn (a &MangadexAPI) order() string {
	return if a.x.config('chapter-reverse').truthy() { 'desc' } else { 'asc' }
}

fn (mut a MangadexAPI) authenticate() ! {
	if a.username == '' {
		return
	}
	username := a.username
	a.headers_auth['Authorization'] = if a.client_id.truthy() {
		a.x.cache('mangadex._authenticate_impl_client-${username}', fn [mut a] () !Value {
			return v(a.authenticate_impl_client()!)
		}, exp: 900, mem: false)!.str()
	} else {
		a.x.cache('mangadex._authenticate_impl_legacy-${username}', fn [mut a] () !Value {
			return v(a.authenticate_impl_legacy()!)
		}, exp: 900, mem: false)!.str()
	}
}

// refresh_token is the cached one, or None.
fn (mut a MangadexAPI) refresh_token(key string) !Value {
	return a.x.cache(key, fn () !Value {
		return value.none_
	}, mem: false)!
}

fn (mut a MangadexAPI) authenticate_impl_client() !string {
	key := "mangadex._refresh_token_cache-(${value.str_repr(a.username)}, 'personal')"
	refresh_token := a.refresh_token(key)!
	mut data := if refresh_token.truthy() {
		a.x.log.info('Refreshing access token')
		value.dict({
			'grant_type':    v('refresh_token')
			'refresh_token': refresh_token
			'client_id':     a.client_id
			'client_secret': a.client_secret
		})
	} else {
		a.x.log.info('Logging in as ${a.username}')
		value.dict({
			'grant_type':    v('password')
			'username':      v(a.username)
			'password':      v(a.password.str())
			'client_id':     a.client_id
			'client_secret': a.client_secret
		})
	}

	a.x.log.debug("Using client-id '${value.slice(a.client_id.str(), 0, 24)}…'")
	url := 'https://auth.mangadex.org/realms/mangadex/protocol/openid-connect/token'

	response := a.x.request(url, method: 'POST', data: data, fatal: .none_)!

	data = response.json() or { value.none_ }
	access_token := data.at('access_token') or {
		check_challenge(response)!
		if data.truthy() {
			message := data.get('error_description').or_(data.get('error'))
			if message.truthy() {
				return exception.authentication(message.str())
			}
		}
		a.x.log.debug('Server response:\n${response.text()}')
		return exception.abort('Unexpected server response')
	}

	if refresh_token != data.get('refresh_token') {
		a.x.cache_update(key, data.at('refresh_token')!, exp: 90 * 86400)
	}

	return 'Bearer ' + access_token.str()
}

fn (mut a MangadexAPI) authenticate_impl_legacy() !string {
	key := 'mangadex._refresh_token_cache-${a.username}'
	refresh_token := a.refresh_token(key)!
	mut url := ''
	mut json := value.none_
	if refresh_token.truthy() {
		a.x.log.info('Refreshing access token')
		url = a.root + '/auth/refresh'
		json = value.dict({
			'token': refresh_token
		})
	} else {
		a.x.log.info('Logging in as ${a.username}')
		url = a.root + '/auth/login'
		json = value.dict({
			'username': v(a.username)
			'password': v(a.password.str())
		})
	}

	a.x.log.debug('Using legacy login method')
	data := a.x.request_json(url, method: 'POST', json: json, fatal: .none_)!
	if data.get('result') != v('ok') {
		return exception.authentication()
	}

	if refresh_token != data.at('token', 'refresh')! {
		a.x.cache_update(key, data.at('token', 'refresh')!, exp: 90 * 86400)
	}

	return 'Bearer ' + data.at('token', 'session')!.str()
}

fn check_challenge(response &http.Response) ! {
	if response.history.len > 0 && response.url.contains('/edge/challenge') {
		return exception.challenge('POWBlock challenge', response.history[0])
	}
}

fn (mut a MangadexAPI) call(endpoint string, params Value, auth bool) !Value {
	url := a.root + endpoint

	for {
		if auth {
			a.authenticate()!
		}
		headers := if auth { a.headers_auth.clone() } else { map[string]string{} }
		response := a.x.request(url, params: params, headers: headers, fatal: .none_)!

		check_challenge(response)!
		if response.status < 400 {
			return response.json()!
		}
		if response.status == 429 {
			until := if ts := response.headers.get('X-RateLimit-Retry-After') {
				v(ts)
			} else {
				value.none_
			}
			a.x.wait(until: until)!
			continue
		}

		mut msgs := []string{}
		for error in response.json()!.at('errors')!.iter()! {
			msgs << '${error.at('title')!}: "${error.at('detail')!}"'
		}
		return exception.abort('${response.status} ${response.reason} (${msgs.join(', ')})')
	}
	return value.none_
}

// languages is the 'lang' option.
fn (a &MangadexAPI) languages() Value {
	lang := a.x.config('lang')
	return if lang.is_str() && lang.s.contains(',') { v(lang.s.split(',')) } else { lang }
}

fn (mut a MangadexAPI) pagination_chapters(endpoint string, query Value, auth bool, emit Emit) ! {
	params := if query.is_none() { value.new_dict() } else { query }

	params.set('translatedLanguage[]', a.languages())
	params.set('includes[]', ['scanlation_group', 'user'])

	a.pagination(endpoint, params, auth, emit)!
}

fn (mut a MangadexAPI) pagination_manga(endpoint string, query Value, auth bool, emit Emit) ! {
	params := if query.is_none() { value.new_dict() } else { query }

	a.pagination(endpoint, params, auth, emit)!
}

fn (mut a MangadexAPI) pagination_covers(endpoint string, query Value, auth bool, emit Emit) ! {
	params := if query.is_none() { value.new_dict() } else { query }

	params.set('locales[]', a.languages())
	params.set('contentRating', value.none_)
	params.set('order[volume]', a.order())

	a.pagination(endpoint, params, auth, emit)!
}

fn (mut a MangadexAPI) pagination(endpoint string, params Value, auth bool, emit Emit) ! {
	if !params.has('contentRating') {
		mut ratings := a.x.config('ratings')
		if ratings.is_none() {
			ratings = v(['safe', 'suggestive', 'erotica', 'pornographic'])
		} else if ratings.is_str() {
			ratings = v(ratings.s.split(','))
		}
		params.set('contentRating[]', ratings)
	}
	params.set('offset', 0)

	api_params := a.x.config('api-parameters')
	if api_params.truthy() {
		for key in api_params.keys() {
			params.delete(key)
		}
		params.update(api_params)
	}

	for {
		data := a.call(endpoint, params, auth)!
		for item in data.at('data')!.iter()! {
			emit(item)!
		}

		offset := data.at('offset')!.int() + data.at('limit')!.int()
		params.set('offset', offset)
		if offset >= data.at('total')!.int() {
			return
		}
	}
}
