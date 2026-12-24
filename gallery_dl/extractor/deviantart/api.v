// Copyright 2015-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module deviantart

import gallery_dl.exception
import gallery_dl.http
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const limit_reached = 'Free download limit reached.'
const client_id = '5388'
const client_secret = '76b08c69cfb27f26d6161f9ab6d061a1'

// DeviantartOAuthAPI is an interface for the DeviantArt OAuth API
//
// https://www.deviantart.com/developers/http/v1/20160316
@[heap]
struct DeviantartOAuthAPI {
mut:
	x        &Deviantart
	headers  map[string]string
	warn_429 bool = true

	delay     f64
	delay_min f64

	mature          string
	manual          bool // the option 'pagination' is 'manual'
	with_folders    bool
	public          bool
	client_id       string
	client_secret   string
	with_metadata   bool
	metadata_params Value
	metadata_public ?bool
	limit           int // of deviations with metadata in a request; 0 for none
	// refresh_token_key is the key of the refresh token in the cache, '' without one.
	refresh_token_key string
}

fn new_oauth_api(mut x Deviantart) !&DeviantartOAuthAPI {
	mut a := &DeviantartOAuthAPI{
		x:       x
		headers: {
			'dA-minor-version': '20210526'
		}
	}

	a.delay = x.config('wait-min', v(0)).f64()
	a.delay_min = if a.delay > 2 { a.delay } else { 2 }

	mature := x.config('mature', v('true'))
	a.mature = if mature.is_str() {
		mature.s
	} else if mature.truthy() {
		'true'
	} else {
		'false'
	}

	a.manual = x.config('pagination') == v('manual')
	a.with_folders = x.config('folders', v(false)).truthy()
	a.public = x.config('public', v(true)).truthy()

	id := x.config('client-id')
	if id.truthy() {
		a.client_id = id.str()
		a.client_secret = x.config('client-secret').str()
	} else {
		a.client_id = client_id
		a.client_secret = client_secret
	}

	token := x.config('refresh-token')
	if token.is_none() || token == v('cache') {
		key := '#' + a.client_id
		if a.refresh_token(key)!.truthy() {
			a.refresh_token_key = key
		}
	} else if token.truthy() {
		a.refresh_token_key = token.str()
	}

	metadata := x.config('metadata', v(false))
	if metadata.truthy() || x.extra {
		a.with_metadata = true

		names := if metadata.is_str() && metadata.s != '' {
			if metadata.s == 'all' {
				['submission', 'camera', 'stats', 'collection', 'gallery']
			} else {
				metadata.s.replace(' ', '').split(',')
			}
		} else {
			metadata.strings()
		}

		a.metadata_params = value.dict({
			'mature_content': v(a.mature)
		})
		if names.len > 0 {
			// extended metadata
			a.limit = 10
			for param in names {
				a.metadata_params.set('ext_' + param, '1')
			}
			if a.metadata_params.has('ext_collection') || a.metadata_params.has('ext_gallery') {
				if a.refresh_token_key != '' {
					a.metadata_public = false
				} else {
					x.log.error("'collection' and 'gallery' metadata require a refresh token")
				}
			}
		} else {
			// base metadata
			a.limit = 50
		}
	}

	x.log.debug('Using ${if a.client_id == client_id { 'default' } else { 'custom' }} API credentials (client-id ${a.client_id})')
	return a
}

// browse_deviantsyouwatch emits deviations from users you watch.
fn (mut a DeviantartOAuthAPI) browse_deviantsyouwatch(offset int, emit Emit) ! {
	endpoint := '/browse/deviantsyouwatch'
	params := value.dict({
		'limit':          v(50)
		'offset':         v(offset)
		'mature_content': v(a.mature)
	})
	a.pagination(endpoint, params, emit, public: false)!
}

// browse_posts_deviantsyouwatch emits posts from users you watch.
fn (mut a DeviantartOAuthAPI) browse_posts_deviantsyouwatch(offset int, emit Emit) ! {
	endpoint := '/browse/posts/deviantsyouwatch'
	params := value.dict({
		'limit':          v(50)
		'offset':         v(offset)
		'mature_content': v(a.mature)
	})
	a.pagination(endpoint, params, emit, public: false, unpack: true)!
}

// browse_tags browses a tag.
fn (mut a DeviantartOAuthAPI) browse_tags(tag string, offset int, emit Emit) ! {
	endpoint := '/browse/tags'
	params := value.dict({
		'tag':            v(tag)
		'offset':         v(offset)
		'limit':          v(50)
		'mature_content': v(a.mature)
	})
	a.pagination(endpoint, params, emit)!
}

fn (mut a DeviantartOAuthAPI) browse_user_journals(username string, offset int, emit Emit) ! {
	a.user_posts_with('/journal/', username, offset, emit)!
}

// user_posts_with emits the posts of a user that have a text in their URL, from an offset on.
fn (mut a DeviantartOAuthAPI) user_posts_with(path string, username string, offset int, emit Emit) ! {
	skipped := value.new_list()
	a.user_profile_posts(username, fn [path, offset, emit, skipped] (post Value) ! {
		if !post.at('url')!.str().contains(path) {
			return
		}
		if skipped.len() < offset {
			skipped.push(value.none_)
			return
		}
		emit(post)!
	})!
}

// collections emits all Deviation-objects contained in a collection folder.
fn (mut a DeviantartOAuthAPI) collections(username string, folder_id string, offset int, emit Emit) ! {
	endpoint := '/collections/' + folder_id
	params := value.dict({
		'username':       v(username)
		'offset':         v(offset)
		'limit':          v(24)
		'mature_content': v(a.mature)
	})
	a.pagination(endpoint, params, emit)!
}

// collections_all emits all deviations in a user's collection.
fn (mut a DeviantartOAuthAPI) collections_all(username string, offset int, emit Emit) ! {
	endpoint := '/collections/all'
	params := value.dict({
		'username':       v(username)
		'offset':         v(offset)
		'limit':          v(24)
		'mature_content': v(a.mature)
	})
	a.pagination(endpoint, params, emit)!
}

// collections_folders are all collection folders of a specific user.
fn (mut a DeviantartOAuthAPI) collections_folders(username string, offset int) !Value {
	endpoint := '/collections/folders'
	params := value.dict({
		'username':       v(username)
		'offset':         v(offset)
		'limit':          v(50)
		'mature_content': v(a.mature)
	})
	return a.pagination_list(endpoint, params, 'results')!
}

fn (mut a DeviantartOAuthAPI) cached_collections_folders(username string) !Value {
	return a.x.cache('deviantart.collections_folders-${username}', fn [mut a, username] () !Value {
		return a.collections_folders(username, 0)!
	})!
}

// comments fetches comments posted on a target.
fn (mut a DeviantartOAuthAPI) comments(target_id string, target_type string, comment_id Value, offset int) !Value {
	endpoint := '/comments/${target_type}/${target_id}'
	params := value.dict({
		'commentid':      comment_id
		'maxdepth':       v('5')
		'offset':         v(offset)
		'limit':          v(50)
		'mature_content': v(a.mature)
	})
	return a.pagination_list(endpoint, params, 'thread')!
}

// deviation queries and returns info about a single Deviation.
fn (mut a DeviantartOAuthAPI) deviation(deviation_id string, public ?bool) !Value {
	endpoint := '/deviation/' + deviation_id

	mut deviation := a.call(endpoint, public: public)!
	if get(deviation, 'is_mature')!.truthy() && public == none && a.refresh_token_key != '' {
		deviation = a.call(endpoint, public: false)!
	}

	if a.with_metadata {
		a.metadata([deviation])!
	}
	if a.with_folders {
		a.folders([deviation])!
	}
	return deviation
}

// deviation_content gets extended content of a single Deviation.
fn (mut a DeviantartOAuthAPI) deviation_content(deviation_id string, public ?bool) !Value {
	endpoint := '/deviation/content'
	params := value.dict({
		'deviationid': v(deviation_id)
	})
	mut content := a.call(endpoint, params: params, public: public)!
	if public or { false }
		&& content.at('html')!.str().starts_with('        <span class="username-with-symbol') {
		if a.refresh_token_key != '' {
			content = a.call(endpoint, params: params, public: false)!
		} else {
			a.x.log.warning('Private Journal')
		}
	}
	return content
}

// deviation_download gets the original file download (if allowed).
fn (mut a DeviantartOAuthAPI) deviation_download(deviation Value, public_ ?bool) !Value {
	endpoint := '/deviation/download/' + deviation.at('deviationid')!.to_str()!
	params := value.dict({
		'mature_content': v(a.mature)
	})

	public := public_ or { a.public }
	index := deviation.at('index')!
	a.x.log.info('${index}: Requesting download URL with ${if public { 'public' } else { 'private' }} token')
	return a.call(endpoint, params: params, public: public, log: false) or {
		if !exception.is_a(err, .authorization) {
			return err
		}
		if exception.name(err) == 'AuthorizationError' {
			// Only this error has the data of the API's response as its message.
			a.x.log.error("${index}: '${limit_reached}'")
		}
		if !public || a.refresh_token_key == '' {
			return err
		}
		a.x.log.info('${index}: Retrying with private token')
		return a.call(endpoint, params: params, public: false)!
	}
}

// deviation_metadata fetches deviation metadata for a set of deviations.
fn (mut a DeviantartOAuthAPI) deviation_metadata(deviations []Value) !Value {
	mut ids := []string{}
	for num, deviation in deviations {
		ids << 'deviationids[${num}]=${deviation.at('deviationid')!}'
	}
	endpoint := '/deviation/metadata?' + ids.join('&')
	return a.call(endpoint, params: a.metadata_params, public: a.metadata_public)!.at('metadata')!
}

// gallery emits all Deviation-objects contained in a gallery folder.
fn (mut a DeviantartOAuthAPI) gallery(username string, folder_id string, offset int, emit Emit, o PaginationArgs) ! {
	endpoint := '/gallery/' + folder_id
	params := value.dict({
		'username':       v(username)
		'offset':         v(offset)
		'limit':          v(24)
		'mature_content': v(a.mature)
		'mode':           v('newest')
	})
	a.pagination(endpoint, params, emit, o)!
}

// gallery_all emits all Deviation-objects of a specific user.
fn (mut a DeviantartOAuthAPI) gallery_all(username string, offset int, emit Emit) ! {
	endpoint := '/gallery/all'
	params := value.dict({
		'username':       v(username)
		'offset':         v(offset)
		'limit':          v(24)
		'mature_content': v(a.mature)
	})
	a.pagination(endpoint, params, emit)!
}

// gallery_folders are all gallery folders of a specific user.
fn (mut a DeviantartOAuthAPI) gallery_folders(username string, offset int) !Value {
	endpoint := '/gallery/folders'
	params := value.dict({
		'username':       v(username)
		'offset':         v(offset)
		'limit':          v(50)
		'mature_content': v(a.mature)
	})
	return a.pagination_list(endpoint, params, 'results')!
}

fn (mut a DeviantartOAuthAPI) cached_gallery_folders(username string) !Value {
	return a.x.cache('deviantart.gallery_folders-${username}', fn [mut a, username] () !Value {
		return a.gallery_folders(username, 0)!
	})!
}

// user_friends emits the users list of friends.
fn (mut a DeviantartOAuthAPI) user_friends(username string, offset int, emit Emit) ! {
	endpoint := '/user/friends/' + username
	params := value.dict({
		'limit':          v(50)
		'offset':         v(offset)
		'mature_content': v(a.mature)
	})
	a.pagination(endpoint, params, emit)!
}

// user_friends_watch watches a user.
fn (mut a DeviantartOAuthAPI) user_friends_watch(username string) !bool {
	endpoint := '/user/friends/watch/' + username
	data := value.dict({
		'watch[friend]':        v('0')
		'watch[deviations]':    v('0')
		'watch[journals]':      v('0')
		'watch[forum_threads]': v('0')
		'watch[critiques]':     v('0')
		'watch[scraps]':        v('0')
		'watch[activity]':      v('0')
		'watch[collections]':   v('0')
		'mature_content':       v(a.mature)
	})
	return success(a.call(endpoint, method: 'POST', data: data, public: false, fatal: false)!)!
}

// user_friends_unwatch unwatches a user.
fn (mut a DeviantartOAuthAPI) user_friends_unwatch(username string) !bool {
	endpoint := '/user/friends/unwatch/' + username
	return success(a.call(endpoint, method: 'POST', public: false, fatal: false)!)!
}

// success is `.get("success")` of what call() returns, which is None after an error.
fn success(data Value) !bool {
	return get(data, 'success')!.truthy()
}

// get is Python's data.get(key) for a value of a response: an AttributeError when it is not a dict.
fn get(data Value, key string) !Value {
	if !data.is_dict() {
		return value.new_error('AttributeError', "'${data.type_name()}' object has no attribute 'get'")
	}
	return data.get(key)
}

// has is Python's `key in data` for a value of a response: a TypeError when nothing can be in it.
fn has(data Value, key string) !bool {
	if data.is_none() || data.is_number() || data.is_bool() {
		return value.new_error('TypeError', "argument of type '${data.type_name()}' is not iterable")
	}
	return data.contains(key)
}

// copied is Python's data.copy() for a value of a response: an AttributeError when it is not a dict or list.
fn copied(data Value) !Value {
	if !data.is_dict() && !data.is_list() {
		return value.new_error('AttributeError', "'${data.type_name()}' object has no attribute 'copy'")
	}
	return data.copy()
}

// user_profile gets user profile information.
fn (mut a DeviantartOAuthAPI) user_profile(username string) !Value {
	endpoint := '/user/profile/' + username
	return a.call(endpoint, fatal: false)!
}

fn (mut a DeviantartOAuthAPI) user_profile_posts(username string, emit Emit) ! {
	endpoint := '/user/profile/posts'
	params := value.dict({
		'username':       v(username)
		'limit':          v(50)
		'mature_content': v(a.mature)
	})
	a.pagination(endpoint, params, emit)!
}

// user_statuses emits status updates of a specific user.
fn (mut a DeviantartOAuthAPI) user_statuses(username string, offset int, emit Emit) ! {
	a.user_posts_with('/status-update/', username, offset, emit)!
}

// authenticate authenticates the application by requesting an access token: a private one with the key
// of a refresh token, else a public one.
fn (mut a DeviantartOAuthAPI) authenticate(refresh_token_key string) ! {
	key := if refresh_token_key == '' { 'None' } else { refresh_token_key }
	a.headers['Authorization'] = a.x.cache('deviantart._authenticate_impl-${key}', fn [mut a, refresh_token_key] () !Value {
		return v(a.authenticate_impl(refresh_token_key)!)
	},
		exp: 3600
		mem: false
	)!.str()
}

fn (mut a DeviantartOAuthAPI) authenticate_impl(refresh_token_key string) !string {
	url := 'https://www.deviantart.com/oauth2/token'
	mut data := value.new_dict()
	if refresh_token_key != '' {
		a.x.log.info('Refreshing private access token')
		data.set('grant_type', 'refresh_token')
		data.set('refresh_token', a.refresh_token(refresh_token_key)!)
	} else {
		a.x.log.info('Requesting public access token')
		data.set('grant_type', 'client_credentials')
	}

	authorization := util.basic_auth(a.client_id, a.client_secret)
	auth := fn [authorization] (mut req http.Prepared) ! {
		req.headers.set('Authorization', authorization)
	}
	response := a.x.request(url, method: 'POST', data: data, auth: auth, fatal: .no)!
	data = response.json()!

	if response.status != 200 {
		a.x.log.debug('Server response: ${data}')
		return exception.authentication('"${get(data, 'error_description')!}" (${data.get('error')})')
	}
	if refresh_token_key != '' {
		a.x.cache_update(refresh_token_cache + refresh_token_key, data.at('refresh_token')!)
	}
	return 'Bearer ' + data.at('access_token')!.to_str()!
}

const refresh_token_cache = 'deviantart._refresh_token_cache-'

// refresh_token is upstream's cached _refresh_token_cache(): the refresh token for a key, which is the
// token itself, or '#' and the client-id.
fn (mut a DeviantartOAuthAPI) refresh_token(key string) !Value {
	return a.x.cache(refresh_token_cache + key, fn [key] () !Value {
		return if key.starts_with('#') { value.none_ } else { v(key) }
	}, mem: false)!
}

@[params]
struct CallArgs {
	fatal  bool = true
	log    bool = true
	public ?bool
	method string
	params Value
	data   Value
}

// call calls an API endpoint.
fn (mut a DeviantartOAuthAPI) call(endpoint string, o CallArgs) !Value {
	url := 'https://www.deviantart.com/api/v1/oauth2' + endpoint
	public := o.public or { a.public }

	for {
		if a.delay != 0 {
			a.x.sleep(a.delay, 'api')
		}

		a.authenticate(if public { '' } else { a.refresh_token_key })!
		response := a.x.request(url,
			method:  o.method
			params:  o.params
			data:    o.data
			headers: a.headers.clone()
			fatal:   .none_
		)!

		data := response.json() or {
			a.x.log.error('Unable to parse API response')
			value.new_dict()
		}

		status := response.status
		if 200 <= status && status < 400 {
			if a.delay > a.delay_min {
				a.delay -= 1
			}
			return data
		}
		if !o.fatal && status != 429 {
			return value.none_
		}

		description := get(data, 'error_description')!
		if description == v('User not found.') {
			return exception.not_found('user or group')
		}
		if description == v('Deviation not downloadable.')
			|| description == v('Only subscribers may have access to this download.') {
			return exception.auth_required([])
		}
		if description == v(limit_reached) {
			return exception.authorization(data.str())
		}

		a.x.log.debug(response.text())
		msg := 'API responded with ${status} ${response.reason}'
		if status == 429 {
			if a.delay < 30 {
				a.delay += 1
			}
			a.x.log.warning('${msg}. Using ${int(a.delay)}s delay.')

			if a.warn_429 && a.delay >= 3 {
				a.warn_429 = false
				if a.client_id == client_id {
					a.x.log.info('Register your own OAuth application and use its credentials to prevent this error: https://gdl-org.github.io/docs/configuration.html#extractor-deviantart-client-id-client-secret')
				}
			}
		} else {
			if o.log {
				a.x.log.error(msg)
			}
			return data
		}
	}
	return value.none_
}

fn (a &DeviantartOAuthAPI) should_switch_tokens(results Value, params Value) !bool {
	if results.len() < params.at('limit')!.int() {
		return true
	}

	if !a.x.jwt {
		for item in results.iter()! {
			if get(item, 'is_mature')!.truthy() {
				return true
			}
		}
	}

	return false
}

@[params]
struct PaginationArgs {
	extend bool = true
	public ?bool
	unpack bool
	key    string = 'results'
}

fn (mut a DeviantartOAuthAPI) pagination(endpoint string, params Value, emit Emit, o PaginationArgs) ! {
	mut warn := true
	mut public := o.public or { a.public }

	limit := params.at('limit')!.int()
	if a.limit > 0 && limit > a.limit {
		params.set('limit', limit / a.limit * a.limit)
	}

	for {
		data := a.call(endpoint, params: params, public: public)!
		mut results := data.at(o.key) or {
			if value.error_name(err) != 'KeyError' {
				return err
			}
			a.x.log.error('Unexpected API response: ${data}')
			return
		}

		if o.unpack {
			journals := value.new_list()
			for item in results.iter()! {
				if has(item, 'journal')! {
					journals.push(item.at('journal')!)
				}
			}
			results = journals
		}
		if o.extend {
			if public && a.should_switch_tokens(results, params)! {
				if a.refresh_token_key != '' {
					a.x.log.debug('Switching to private access token')
					public = false
					continue
				} else if data.at('has_more')!.truthy() && warn {
					warn = false
					a.x.log.warning("Private or mature deviations detected! Run 'gallery-dl oauth:deviantart' " +
						'and follow the instructions to be able to access them.')
				}
			}

			// "statusid" cannot be used instead
			if results.truthy() && has(results.idx(0)!, 'deviationid')! {
				if a.with_metadata {
					a.metadata(results.arr())!
				}
				if a.with_folders {
					a.folders(results.arr())!
				}
			} else { // attempt to fix "deleted" deviations
				for result in results.iter()! {
					// shared deviations
					items := get(result, 'items')!
					if !items.truthy() {
						continue
					}
					for item in items.iter()! {
						if !has(item, 'deviation')! {
							continue
						}
						dev := item.at('deviation')!
						if !dev.at('is_deleted')!.truthy() {
							continue
						}
						patch := a.call('/deviation/' + dev.at('deviationid')!.to_str()!,
							fatal: false
						)!
						if patch.truthy() {
							dev.update(patch)
						}
					}
				}
			}
		}

		for result in results.iter()! {
			emit(result)!
		}

		if !data.at('has_more')!.truthy() && (!a.manual || !results.truthy() || !o.extend) {
			return
		}

		if data.has('next_cursor') {
			next_cursor := data.at('next_cursor')!
			if !next_cursor.truthy() {
				return
			}
			params.set('offset', value.none_)
			params.set('cursor', next_cursor)
		} else if !data.at('next_offset')!.is_none() {
			params.set('offset', data.at('next_offset')!)
			params.set('cursor', value.none_)
		} else {
			if params.get('offset').is_none() {
				return
			}
			params.set('offset', params.at('offset')!.to_int()!.int() + results.len())
		}
	}
}

fn (mut a DeviantartOAuthAPI) pagination_list(endpoint string, params Value, key string) !Value {
	return v(value.collect(fn [mut a, endpoint, params, key] (emit Emit) ! {
		a.pagination(endpoint, params, emit, extend: false, key: key)!
	})!)
}

// metadata adds extended metadata to each deviation object.
fn (mut a DeviantartOAuthAPI) metadata(deviations []Value) ! {
	n := a.limit
	for index := 0; index < deviations.len; index += n {
		end := if index + n < deviations.len { index + n } else { deviations.len }
		a.metadata_batch(deviations[index..end])!
	}
}

// metadata_batch fetches extended metadata for a single batch of deviations.
fn (mut a DeviantartOAuthAPI) metadata_batch(deviations []Value) ! {
	for i, metadata in a.deviation_metadata(deviations)!.iter()! {
		if i >= deviations.len {
			break
		}
		deviation := deviations[i]
		deviation.update(metadata)
		tags := value.new_list()
		for tag in deviation.at('tags')!.iter()! {
			tags.push(tag.at('tag_name')!)
		}
		deviation.set('tags', tags)
	}
}

// folders adds a list of all containing folders to each deviation object.
fn (mut a DeviantartOAuthAPI) folders(deviations []Value) ! {
	for deviation in deviations {
		username := deviation.at('author', 'username')!.str()
		dmap := a.x.cache('deviantart._folders_map-${username}', fn [mut a, username] () !Value {
			return a.folders_map(username)!
		})!
		deviation.set('folders', dmap.setdefault(deviation.at('deviationid')!.str(), value.new_list()))
	}
}

// folders_map generates a deviation_id -> folders mapping for 'username'.
fn (mut a DeviantartOAuthAPI) folders_map(username string) !Value {
	a.x.log.info("Collecting folder information for '${username}'")
	folders := a.cached_gallery_folders(username)!

	// create 'folderid'-to-'folder' mapping
	fmap := value.new_dict()
	for folder in folders.arr() {
		fmap.set(folder.at('folderid')!.str(), folder)
	}

	// add parent names to folders, but ignore "Featured" as parent
	featured := folders.idx(0)!.at('folderid')!
	mut done := false

	for !done {
		done = true
		for folder in folders.arr() {
			parent_id := folder.at('parent')!
			if !parent_id.truthy() {
			} else if parent_id == featured {
				folder.set('parent', value.none_)
			} else {
				parent := fmap.at(parent_id.str())!
				if parent.at('parent')!.truthy() {
					done = false
				} else {
					folder.set('name', '${parent.at('name')!}/${folder.at('name')!}')
					folder.set('parent', value.none_)
				}
			}
		}
	}

	// map deviationids to folder names
	dmap := value.new_dict()
	for folder in folders.arr() {
		a.gallery(username, folder.at('folderid')!.to_str()!, 0, fn [dmap, folder] (deviation Value) ! {
			dmap.setdefault(deviation.at('deviationid')!.str(), value.new_list()).push(folder.at('name')!)
		}, extend: false)!
	}
	return dmap
}

// DeviantartEclipseAPI is an interface to the DeviantArt Eclipse API.
@[heap]
struct DeviantartEclipseAPI {
mut:
	x          &Deviantart
	csrf_token string
}

fn new_eclipse_api(mut x Deviantart) &DeviantartEclipseAPI {
	return &DeviantartEclipseAPI{
		x: x
	}
}

fn (mut a DeviantartEclipseAPI) deviation_extended_fetch(deviation_id Value, user Value, kind string) !Value {
	endpoint := '/_puppy/dadeviation/init'
	params := value.dict({
		'deviationid':      deviation_id
		'username':         user
		'type':             v(kind)
		'include_session':  v('false')
		'expand':           v('deviation.related')
		'da_minor_version': v('20230710')
	})
	return a.call(endpoint, params)!
}

fn (mut a DeviantartEclipseAPI) deviation_media(deviation_id string) !Value {
	endpoint := '/_puppy/dadeviation/media'
	params := value.dict({
		'deviationid': v(deviation_id)
	})
	return a.call(endpoint, params)!
}

fn (mut a DeviantartEclipseAPI) gallery_scraps(user string, offset int, emit Emit) ! {
	endpoint := '/_puppy/dashared/gallection/contents'
	params := value.dict({
		'username':      v(user)
		'type':          v('gallery')
		'offset':        v(offset)
		'limit':         v(24)
		'scraps_folder': v('true')
	})
	a.pagination(endpoint, params, 'results', emit)!
}

fn (mut a DeviantartEclipseAPI) galleries_search(user string, query Value, offset int, order Value, emit Emit) ! {
	endpoint := '/_puppy/dashared/gallection/search'
	params := value.dict({
		'username': v(user)
		'type':     v('gallery')
		'order':    order
		'q':        query
		'offset':   v(offset)
		'limit':    v(24)
	})
	a.pagination(endpoint, params, 'results', emit)!
}

fn (mut a DeviantartEclipseAPI) search_deviations(params Value, emit Emit) ! {
	endpoint := '/_puppy/dabrowse/search/deviations'
	a.pagination(endpoint, params, 'deviations', emit)!
}

fn (mut a DeviantartEclipseAPI) user_info(user string) !Value {
	endpoint := '/_puppy/dauserprofile/init/about'
	params := value.dict({
		'username': v(user)
	})
	return a.call(endpoint, params)!
}

fn (mut a DeviantartEclipseAPI) call(endpoint string, params Value) !Value {
	url := 'https://www.deviantart.com' + endpoint
	params.set('csrf_token', if a.csrf_token != '' { a.csrf_token } else { a.fetch_csrf_token()! })

	response := a.x.limited_request(url, params: params, fatal: .none_)!

	return response.json() or {
		value.dict({
			'error': v(response.text())
		})
	}
}

fn (mut a DeviantartEclipseAPI) pagination(endpoint string, params Value, key string, emit Emit) ! {
	limit := params.get_or('limit', 24)
	mut warn := true

	for {
		data := a.call(endpoint, params)!

		results := get(data, key)!
		if results.is_none() {
			return
		}
		// the limit of a search is that of the URL, a str: comparing it is an error
		if v(results.len()).compare(limit)! < 0 && warn && data.get('hasMore').truthy() {
			warn = false
			a.x.log.warning('Private deviations detected! Provide login credentials or session cookies to be able to access them.')
		}
		for result in results.iter()! {
			emit(result)!
		}

		if !data.get('hasMore').truthy() {
			return
		}

		if data.has('nextCursor') {
			params.set('offset', value.none_)
			params.set('cursor', data.at('nextCursor')!)
		} else if data.has('nextOffset') {
			params.set('offset', data.at('nextOffset')!)
			params.set('cursor', value.none_)
		} else if params.get('offset').is_none() {
			return
		} else {
			params.set('offset', params.at('offset')!.to_int()!.int() + results.len())
		}
	}
}

fn (mut a DeviantartEclipseAPI) fetch_csrf_token() !string {
	page := a.x.limited_request(a.x.root + '/')!.text()
	a.csrf_token = text.extr(page, "window.__CSRF_TOKEN__ = '", "'")
	return a.csrf_token
}

// eclipse_media is the URL of a file in a format, and all of its formats.
fn eclipse_media(media Value, format string) !(string, Value) {
	mut url := media.at('baseUri')!.to_str()!

	formats := value.new_dict()
	for fmt in media.at('types')!.iter()! {
		formats.set(fmt.at('t')!.str(), fmt)
	}

	tokens := media.get('token')
	if tokens.truthy() {
		if tokens.len() <= 1 {
			fmt := formats.at(format)!
			if fmt.has('c') {
				url += fmt.at('c')!.as_str('replace')!.replace('<prettyName>', media.at('prettyName')!.str())
			}
		}
		url += '?token='
		url += tokens.idx(-1)!.to_str()!
	}

	return url, formats
}
