// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.
module pixiv

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.http
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, v }

pub const client_id = 'MOBrBDS8blbauoSck0ZfDbtuzpyT'
pub const client_secret = 'lsACyCD94FhDUtGTXi3QzcFE2uU1hqtDaKeqrdwj'
const hash_secret = '28c1fdd170a5204386cb1313c7077b34f83e4aaf4aa829ce78c231e05b0bae2c'

// PixivAppAPI is a minimal interface for the Pixiv App API for mobile devices.
//
// For a more complete implementation or documentation, see
// - https://github.com/upbit/pixivpy
// - https://gist.github.com/ZipFile/3ba99b47162c23f8aea5d5942bb557b1
@[heap]
struct PixivAppAPI {
	username      Value // None without a login
	client_id     Value
	client_secret Value
	refresh_token Value
mut:
	extractor &Pixiv
	user      Value // who is logged in
	params    Value // of the last page
	data      Value // what the first page has besides its items
}

fn new_api(mut x Pixiv) !&PixivAppAPI {
	username, _ := x.get_auth_info()!
	name := if username != '' { v(username) } else { x.config('username') }

	x.headers_web = x.session.headers.copy()
	x.session.headers.update(http.new_headers({
		'App-OS':         'ios'
		'App-OS-Version': '16.7.2'
		'App-Version':    '7.19.1'
		'User-Agent':     'PixivIOSApp/7.19.1 (iOS 16.7.2; iPhone12,8)'
		'Referer':        'https://app-api.pixiv.net/'
	}))

	id := x.config('client-id', v(client_id))
	secret := x.config('client-secret', v(client_secret))

	mut token := x.config('refresh-token')
	if token.is_none() || token == v('cache') {
		token = x.cache('pixiv._refresh_token_cache-${name}', refresh_token_cache, mem: false)!
	}
	return &PixivAppAPI{
		extractor:     x.pixiv()
		username:      name
		client_id:     id
		client_secret: secret
		refresh_token: token
	}
}

// login logs in and gains an access token.
fn (mut a PixivAppAPI) login() ! {
	data := a.extractor.cache('pixiv._login_impl-${a.username}', fn [mut a] () !Value {
		return a.login_impl()!
	},
		exp: 3600
		mem: false
	)!
	a.user = data.idx(0)!
	a.extractor.session.headers.set('Authorization', data.idx(1)!.str())
}

fn (mut a PixivAppAPI) login_impl() !Value {
	if !a.refresh_token.truthy() {
		return exception.authentication("'refresh-token' required.\nRun `gallery-dl oauth:pixiv` to get one.")
	}

	a.extractor.log.info('Refreshing access token')
	url := 'https://oauth.secure.pixiv.net/auth/token'
	time := dt.now().strftime('%Y-%m-%dT%H:%M:%S+00:00')

	response := a.extractor.request(url,
		method:  'POST'
		headers: {
			'X-Client-Time': time
			'X-Client-Hash': util.md5(time + hash_secret)
		}
		data:    dict({
			'client_id':      a.client_id
			'client_secret':  a.client_secret
			'grant_type':     v('refresh_token')
			'refresh_token':  a.refresh_token
			'get_secure_url': v('1')
		})
		fatal:   .no
	)!
	if response.status >= 400 {
		a.extractor.log.debug(response.text())
		return exception.authentication('Invalid refresh token')
	}

	data := response.json()!.at('response')!
	return v([data.at('user')!, v('Bearer ' + data.at('access_token')!.to_str()!)])
}

fn (mut a PixivAppAPI) illust_detail(illust_id Value) !Value {
	return a.call('/v1/illust/detail', dict({
		'illust_id': illust_id
	}))!.at('illust')!
}

fn (mut a PixivAppAPI) illust_bookmark_detail(illust_id Value) !Value {
	return a.call('/v2/illust/bookmark/detail', dict({
		'illust_id': illust_id
	}))!.at('bookmark_detail')!
}

fn (mut a PixivAppAPI) illust_comments(illust_id Value, emit Emit) ! {
	a.pagination('/v3/illust/comments', dict({
		'illust_id': illust_id
	}), emit, key_items: 'comments')!
}

fn (mut a PixivAppAPI) illust_follow(restrict string, emit Emit) ! {
	a.pagination('/v2/illust/follow', dict({
		'restrict': v(restrict)
	}), emit)!
}

fn (mut a PixivAppAPI) illust_ranking(mode string, date string, emit Emit) ! {
	a.pagination('/v1/illust/ranking', dict({
		'mode': v(mode)
		'date': v(date)
	}), emit)!
}

fn (mut a PixivAppAPI) illust_related(illust_id Value, emit Emit) ! {
	a.pagination('/v2/illust/related', dict({
		'illust_id': illust_id
	}), emit)!
}

fn (mut a PixivAppAPI) illust_series(series_id Value, offset int, emit Emit) ! {
	a.pagination('/v1/illust/series', dict({
		'illust_series_id': series_id
		'offset':           v(offset)
	}), emit, key_data: 'illust_series_detail')!
}

fn (mut a PixivAppAPI) novel_bookmark_detail(novel_id Value) !Value {
	return a.call('/v2/novel/bookmark/detail', dict({
		'novel_id': novel_id
	}))!.at('bookmark_detail')!
}

fn (mut a PixivAppAPI) novel_comments(novel_id Value, emit Emit) ! {
	a.pagination('/v1/novel/comments', dict({
		'novel_id': novel_id
	}), emit, key_items: 'comments')!
}

fn (mut a PixivAppAPI) novel_detail(novel_id Value) !Value {
	return a.call('/v2/novel/detail', dict({
		'novel_id': novel_id
	}))!.at('novel')!
}

fn (mut a PixivAppAPI) novel_series(series_id Value, emit Emit) ! {
	a.pagination('/v1/novel/series', dict({
		'series_id': series_id
	}), emit, key_items: 'novels')!
}

fn (mut a PixivAppAPI) novel_text(novel_id Value) !Value {
	return a.call('/v1/novel/text', dict({
		'novel_id': novel_id
	}))!
}

fn (mut a PixivAppAPI) novel_webview(novel_id Value) !Value {
	return a.call('/webview/v2/novel', dict({
		'id':             novel_id
		'viewer_version': v('20221031_ai')
	}), parse: novel_webview_parse)!
}

fn novel_webview_parse(response &http.Response) !Value {
	return util.json_loads(text.extr(response.text(), 'novel: ', ',\n'))!
}

@[params]
struct SearchArgs {
	sort       Value
	target     Value
	duration   Value
	date_start Value
	date_end   Value
}

fn (mut a PixivAppAPI) search_illust(word string, emit Emit, o SearchArgs) ! {
	a.pagination_search('/v1/search/illust', dict({
		'word':          v(word)
		'search_target': o.target
		'sort':          o.sort
		'duration':      o.duration
		'start_date':    o.date_start
		'end_date':      o.date_end
	}), emit)!
}

// user_bookmarks_illust emits the illusts bookmarked by a user.
fn (mut a PixivAppAPI) user_bookmarks_illust(user_id Value, tag Value, restrict string, max_id Value, emit Emit) ! {
	a.pagination('/v1/user/bookmarks/illust', dict({
		'user_id':         user_id
		'tag':             tag
		'restrict':        v(restrict)
		'max_bookmark_id': max_id
	}), emit)!
}

// user_bookmarks_novel emits the novels bookmarked by a user.
fn (mut a PixivAppAPI) user_bookmarks_novel(user_id Value, tag Value, restrict string, max_id Value, emit Emit) ! {
	a.pagination('/v1/user/bookmarks/novel', dict({
		'user_id':         user_id
		'tag':             tag
		'restrict':        v(restrict)
		'max_bookmark_id': max_id
	}), emit, key_items: 'novels')!
}

// user_bookmark_tags_illust emits the bookmark tags defined by a user.
fn (mut a PixivAppAPI) user_bookmark_tags_illust(user_id Value, restrict string, emit Emit) ! {
	a.pagination('/v1/user/bookmark-tags/illust', dict({
		'user_id':  user_id
		'restrict': v(restrict)
	}), emit, key_items: 'bookmark_tags')!
}

// user_detail is the cached user_detail_impl().
fn (mut a PixivAppAPI) user_detail(user_id Value, fatal bool) !Value {
	return a.extractor.cache('pixiv._user_detail_impl-${user_id}', fn [mut a, user_id, fatal] () !Value {
		return a.user_detail_impl(user_id, fatal)!
	})!
}

fn (mut a PixivAppAPI) user_detail_impl(user_id Value, fatal bool) !Value {
	return a.call('/v1/user/detail', dict({
		'user_id': user_id
	}), fatal: fatal)!
}

fn (mut a PixivAppAPI) user_following(user_id Value, restrict string, emit Emit) ! {
	a.pagination('/v1/user/following', dict({
		'user_id':  user_id
		'restrict': v(restrict)
	}), emit, key_items: 'user_previews')!
}

fn (mut a PixivAppAPI) user_illusts(user_id Value, emit Emit) ! {
	a.pagination('/v1/user/illusts', dict({
		'user_id': user_id
	}), emit, key_user: 'user')!
}

fn (mut a PixivAppAPI) user_novels(user_id Value, emit Emit) ! {
	a.pagination('/v1/user/novels', dict({
		'user_id': user_id
	}), emit, key_items: 'novels')!
}

fn (mut a PixivAppAPI) ugoira_metadata(illust_id Value) !Value {
	return a.call('/v1/ugoira/metadata', dict({
		'illust_id': illust_id
	}))!.at('ugoira_metadata')!
}

@[params]
struct CallArgs {
	parse fn (response &http.Response) !Value = response_json
	fatal bool = true
}

fn response_json(response &http.Response) !Value {
	return response.json()!
}

fn (mut a PixivAppAPI) call(endpoint string, params Value, o CallArgs) !Value {
	url := 'https://app-api.pixiv.net' + endpoint

	for {
		a.login()!
		response := a.extractor.request(url, params: params, fatal: .no)!
		data := o.parse(response)!

		if !data.has('error') || !o.fatal {
			return data
		}

		a.extractor.log.debug(data.str())

		if response.status == 404 {
			return exception.not_found('')
		}

		error_ := data.at('error')!
		if !error_.is_dict() {
			return value.new_error('AttributeError', "'${error_.type_name()}' object has no attribute 'get'")
		}
		if text.lower(error_.get('message').or_(v('')).str()).contains('rate limit') {
			a.extractor.wait(seconds: 300)!
			continue
		}

		msg := error_.get('user_message').or_(error_.get('message'))
		if !msg.truthy() {
			// upstream adds the dict to a str
			error_.to_str()!
		}
		return exception.abort("API request failed: '${msg}'")
	}
	return error('unreachable')
}

@[params]
struct PaginationArgs {
	key_items string = 'illusts'
	key_data  string
	key_user  string
}

fn (mut a PixivAppAPI) pagination(endpoint string, params Value, emit Emit, o PaginationArgs) ! {
	mut data := a.call(endpoint, params)!

	if o.key_data != '' {
		a.data = data.get(o.key_data)
	}
	if o.key_user != '' && !data.at(o.key_user)!.get('id').truthy() {
		user := a.user_detail(a.extractor.user_id, false)!
		if user.get('error').truthy() {
			return exception.not_found('user')
		}
		return
	}

	for {
		for item in data.at(o.key_items)!.iter()! {
			emit(item)!
		}

		next_url := data.at('next_url')!
		if !next_url.truthy() {
			return
		}
		a.params = text.parse_query(next_url.str().all_after_last('?'))
		data = a.call(endpoint, a.params)!
	}
}

fn (mut a PixivAppAPI) pagination_search(endpoint string, first Value, emit Emit) ! {
	mut params := first
	sort := params.at('sort')!
	mut date_key := ''
	mut date_off := dt.timedelta()
	mut direction := 1 // of the dates: 1 when they go down, and -1 when they go up
	if sort == v('date_desc') {
		date_key = 'end_date'
		date_off = dt.timedelta(days: 1)
	} else if sort == v('date_asc') {
		date_key = 'start_date'
		date_off = dt.timedelta(days: -1)
		direction = -1
	}
	mut date_last := value.none_

	for {
		data := a.call(endpoint, params)!

		works := data.at('illusts')!
		if date_last.is_none() {
			for work in works.iter()! {
				emit(work)!
			}
		} else if date_last.compare(works.idx(-1)!.at('create_date')!)! * direction >= 0 {
			for work in works.iter()! {
				if date_last.is_none() {
					emit(work)!
				} else if date_last.compare(work.at('create_date')!)! * direction >= 0 {
					date_last = value.none_
				}
			}
		}

		next_url := data.get('next_url')
		if !next_url.truthy() {
			return
		}
		params = text.parse_query(next_url.str().all_after_last('?'))

		if date_key != '' && text.parse_int(params.get('offset')) >= 5000 {
			date_last = works.idx(-1)!.at('create_date')!
			date_val := dt.parse_iso(date_last).add(date_off)!.strftime('%Y-%m-%d')
			a.extractor.log.info("Reached 'offset' >= 5000; Updating '${date_key}' to '${date_val}'")
			params.set(date_key, date_val)
			params.delete('offset')
		}
	}
}

fn refresh_token_cache() !Value {
	return value.none_
}
