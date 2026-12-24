// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://sankaku.app/
module sankaku

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:(?:chan|www|beta|black|white)\.sankakucomplex\.com|sankaku\.app)(?:/[a-z]{2}(?:[-_][A-Z]{2})?)?'

// site is what the classes have in common.
const site = Class{
	category:     'sankaku'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	root:         'https://sankaku.app'
}

pub const classes = [
	Class{
		...site
		name:          'SankakuTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'(?:/posts)?/?\?([^#]*)'
		example:       'https://sankaku.app/?tags=TAG'
		new:           fn () Site {
			return &SankakuTag{}
		}
	},
	Class{
		...site
		name:          'SankakuPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool[id]} {pool[name_en]}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       base_pattern + r'/(?:books|pools?/show)/(\w+)'
		example:       'https://sankaku.app/books/12345'
		new:           fn () Site {
			return &SankakuPool{}
		}
	},
	Class{
		...site
		name:        'SankakuPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/posts?(?:/show)?/(\w+)'
		example:     'https://sankaku.app/post/show/12345'
		new:         fn () Site {
			return &SankakuPost{}
		}
	},
	Class{
		...site
		name:        'SankakuBooksExtractor'
		subcategory: 'books'
		pattern:     base_pattern + r'/books/?\?([^#]*)'
		example:     'https://sankaku.app/books?tags=TAG'
		new:         fn () Site {
			return &SankakuBooks{}
		}
	},
]

const tag_types = {
	'0': 'general'
	'1': 'artist'
	'2': 'studio'
	'3': 'copyright'
	'4': 'character'
	'5': 'genre'
	'6': ''
	'7': ''
	'8': 'medium'
	'9': 'meta'
}

// Shared is what upstream keeps in the class SankakuExtractor itself.
@[heap]
struct Shared {
mut:
	warning bool = true
}

const shared_ = &Shared{}

// SankakuExtractor is embedded in the struct of a sankaku site.
pub struct SankakuExtractor {
	booru.BooruExtractor
pub mut:
	api &SankakuAPI = unsafe { nil }
mut:
	extended bool // tags by the category system of chan.sankakucomplex.com
}

pub fn (mut x SankakuExtractor) skip_files(num int) !int {
	return 0
}

pub fn (mut x SankakuExtractor) import_blacklist() !Value {
	x.log.info('Importing account blacklist')
	x.api.authenticate()!
	return x.api.users_blacklist()!
}

pub fn (mut x SankakuExtractor) init() ! {
	x.api = new_api(mut x.BooruExtractor)!
	x.extended = x.config('tags') == v('extended')
}

pub fn (mut x SankakuExtractor) file_url(post Value) !Value {
	url := post.at('file_url')!
	if !url.truthy() {
		mut shared := unsafe { shared_ }
		status := post.at('status')!
		if status != v('active') {
			x.log.warning('Unable to download post ${post.at('id')!} (${status})')
		} else if shared.warning {
			x.log.warning("Login required to download 'contentious_content' posts")
			shared.warning = false
		}
	} else if url.idx(4)!.str() != 's' {
		return v('https' + value.slice(url.str(), 4))
	}
	return url
}

pub fn (mut x SankakuExtractor) prepare(post Value) ! {
	created_at := post.at('created_at', 's')!
	post.set('created_at', created_at)
	post.set('date', dt.parse_ts(created_at))
	tags := if post.has('tag_names') { post.pop('tag_names') } else { new_list() }
	post.set('tags', tags)
	post.set('tag_string', tags.iter()!.map(it.str()).join(' '))
	post.set('_http_validate', value.func('_check_expired', check_expired))
}

fn check_expired(args []Value) !Value {
	response := args[0]
	return v(!response.get('history').truthy()
		|| !response.get('url').str().contains('.com/expired.png'))
}

pub fn (mut x SankakuExtractor) tags(post Value, page string) ! {
	if x.extended {
		x.tags_extended(post)!
		return
	}

	mut tags := map[string][]string{}
	for tag in x.api.tags(post.at('id')!.str())!.iter()! {
		name := tag.at('name')!
		if name.truthy() {
			tags[tag.at('type')!.repr()] << text.lower(name.as_str('lower')!).replace(' ', '_')
		}
	}
	for typ, values in tags {
		name := tag_types[typ] or { return value.new_error('KeyError', typ) }
		post.set('tags_' + name, values)
		post.set('tag_string_' + name, values.join(' '))
	}
}

fn (mut x SankakuExtractor) tags_extended(post Value) ! {
	page := x.post_page(post) or {
		x.log.warning('${post.at('id')!}: Failed to extract extended tag categories (${exception.name(err)}: ${err.msg()})')
		return
	}

	mut tags := map[string][]string{}
	tag_sidebar := text.extr(page, '<ul id="tag-sidebar"', '</ul>')
	for tag in re.re(r"tag-type-([^\x22' ]+).*?\?tags=([^\x22'&]+)").findall_groups(tag_sidebar) {
		tags[tag[0]] << text.unescape(text.unquote(tag[1]))
	}
	for typ, values in tags {
		post.set('tags_' + typ, values)
		post.set('tag_string_' + typ, values.join(' '))
	}
}

fn (mut x SankakuExtractor) post_page(post Value) !string {
	id := post.at('id')!
	if !id.is_str() {
		return value.new_error('TypeError', 'can only concatenate str (not "${id.type_name()}") to str')
	}
	url := 'https://chan.sankakucomplex.com/posts/' + id.s
	return x.request(url,
		headers: {
			'Referer': url
		}
	)!.text()
}

pub fn (mut x SankakuExtractor) notes(post Value, page string) ! {
	if post.get('has_notes').truthy() {
		notes := x.api.notes(post.at('id')!.str())!
		post.set('notes', notes)
		for note in notes.iter()! {
			note.set('created_at', note.at('created_at', 's')!)
			note.set('updated_at', note.at('updated_at', 's')!)
		}
	} else {
		post.set('notes', new_list())
	}
}

// SankakuTag extracts images from sankaku.app by search-tags.
pub struct SankakuTag {
	SankakuExtractor
pub mut:
	tags_ string
}

pub fn (mut x SankakuTag) setup() ! {
	x.tags_ = search_tags(x.group(0))

	if x.tags_.contains('date:') {
		// rewrite 'date:' tags (#1790)
		x.tags_ = re.re(r'date:(\d\d)[.-](\d\d)[.-](\d\d\d\d)(?!T)').sub(r'date:\3-\2-\1T00:00',
			x.tags_)
		x.tags_ = re.re(r'date:(\d\d\d\d)[.-](\d\d)[.-](\d\d)(?!T)').sub(r'date:\1-\2-\3T00:00',
			x.tags_)
	}
}

// search_tags are the tags of a URL's query string.
fn search_tags(qs string) string {
	query := text.parse_query(qs)
	return text.unquote(query.get_or('tags', '').str().replace('+', ' '))
}

fn (mut x SankakuTag) items() ! {
	booru.items(mut x)!
}

pub fn (mut x SankakuTag) metadata() !Value {
	return dict({
		'search_tags': v(x.tags_)
	})
}

pub fn (mut x SankakuTag) posts(emit Emit) ! {
	if x.tags_.contains('parent:') {
		x.api.posts_keyset(dict({
			'tags': v(re.re(r'\bparent:(\w+)').sub(r'id_range:\1', x.tags_))
		}), emit)!
	}

	x.api.posts_keyset(dict({
		'tags': v(x.tags_)
	}), emit)!
}

// SankakuPool extracts image pools or books from sankaku.app.
pub struct SankakuPool {
	SankakuExtractor
mut:
	posts_ Value
}

fn (mut x SankakuPool) items() ! {
	booru.items(mut x)!
}

pub fn (mut x SankakuPool) metadata() !Value {
	pool := x.api.pools(x.group(0))!
	for key in ['tags', 'artist_tags'] {
		names := new_list()
		for tag in pool.at(key)!.iter()! {
			names.push(tag.at('name')!)
		}
		pool.set(key, names)
	}

	x.posts_ = pool.at('posts')!
	pool.delete('posts')
	for i, post in x.posts_.iter()! {
		post.set('num', i + 1)
	}

	return dict({
		'pool': pool
	})
}

pub fn (mut x SankakuPool) posts(emit Emit) ! {
	for post in x.posts_.iter()! {
		emit(post)!
	}
}

// SankakuPost extracts single posts from sankaku.app.
pub struct SankakuPost {
	SankakuExtractor
}

fn (mut x SankakuPost) items() ! {
	booru.items(mut x)!
}

pub fn (mut x SankakuPost) posts(emit Emit) ! {
	for post in x.api.posts(x.group(0))!.iter()! {
		emit(post)!
	}
}

// SankakuBooks extracts books by tag search on sankaku.app.
struct SankakuBooks {
	SankakuExtractor
mut:
	tags_ string
}

fn (mut x SankakuBooks) setup() ! {
	x.tags_ = search_tags(x.group(0))
}

fn (mut x SankakuBooks) items() ! {
	params := dict({
		'tags':      v(x.tags_)
		'pool_type': v('0')
	})
	x.api.pools_keyset(params, fn [mut x] (pool Value) ! {
		pool.set('_extractor', 'SankakuPoolExtractor')
		url := 'https://sankaku.app/books/' + pool.at('id')!.str()
		x.yield_queue(url, pool)!
	})!
}

// SankakuAPI is an interface for the sankaku.app API.
@[heap]
pub struct SankakuAPI {
pub mut:
	root    string = 'https://sankakuapi.com'
	version Value
	headers Value
mut:
	extractor &booru.BooruExtractor
	username  string
	password  util.Secret
}

// new_api makes the API for an extractor.
pub fn new_api(mut x booru.BooruExtractor) !&SankakuAPI {
	username, password := x.get_auth_info()!
	mut api := &SankakuAPI{
		extractor: unsafe { &x }
		username:  username
		password:  password
	}
	api.headers = dict({
		'Accept':      v('application/vnd.sankaku.api+json;v=2')
		'Api-Version': api.version
		'Origin':      v(x.root)
	})
	return api
}

fn (mut a SankakuAPI) notes(post_id string) !Value {
	params := dict({
		'lang': v('en')
	})
	return a.call('/posts/${post_id}/notes', params)!
}

fn (mut a SankakuAPI) tags(post_id string) !Value {
	endpoint := '/posts/${post_id}/tags'
	mut page := 1
	params := dict({
		'lang':  v('en')
		'page':  v(page)
		'limit': v(100)
	})

	tags := new_list()
	for {
		data := a.call(endpoint, params)!

		tags_new := data.at('data')!
		if !tags_new.truthy() {
			return tags
		}
		tags.extend(tags_new)

		if tags_new.len() < 80 || v(tags.len()).compare(data.at('total')!)! >= 0 {
			return tags
		}
		page++
		params.set('page', page)
	}
	return tags
}

fn (mut a SankakuAPI) pools(pool_id string) !Value {
	params := dict({
		'lang': v('en')
	})
	return a.call('/pools/' + pool_id, params)!
}

fn (mut a SankakuAPI) pools_keyset(params Value, emit Emit) ! {
	a.pagination('/pools/keyset', params, emit)!
}

fn (mut a SankakuAPI) pools_series(params Value, emit Emit) ! {
	params_ := dict({
		'lang':        v('en')
		'filledPools': v('true')
		'includes[]':  v('pools')
	})
	params_.update(params)
	a.pagination('/poolseriesv2', params, emit)!
}

fn (mut a SankakuAPI) posts(post_id string) !Value {
	params := dict({
		'lang':  v('en')
		'page':  v('1')
		'limit': v('1')
		'tags':  v((if post_id.len_utf8() == 32 { 'md5:' } else { 'id_range:' }) + post_id)
	})
	return a.call('/v2/posts', params)!
}

fn (mut a SankakuAPI) posts_keyset(params Value, emit Emit) ! {
	a.pagination('/v2/posts/keyset', params, emit)!
}

fn (mut a SankakuAPI) users_blacklist() !Value {
	endpoint := '/users/blacklist'
	mut page := 1
	limit := 100
	params := dict({
		'entity': v('tags')
		'lang':   v('en')
		'page':   v(page)
		'limit':  v(limit)
	})

	results := new_list()
	for {
		data := a.call(endpoint, params)!

		items := data.get('list')
		if items.is_none() {
			return value.new_error('TypeError', "object of type 'NoneType' has no len()")
		}
		for result in items.iter()! {
			results.push(result.at('tags')!.iter()!.map(it.str()).join(' '))
		}

		if items.len() < limit {
			break
		}
		page++
		params.set('page', page)
	}
	return results
}

fn (mut a SankakuAPI) authenticate() ! {
	if a.username == '' {
		return
	}
	a.headers.set('Authorization', a.extractor.cache('sankaku._authenticate_impl-${a.username}', fn [mut a] () !Value {
		return a.authenticate_impl(a.username, a.password.str())!
	},
		exp: 365 * 86400
		mem: false
	)!)
}

fn (mut a SankakuAPI) authenticate_impl(username string, password string) !Value {
	a.extractor.log.info('Logging in as ${username}')

	a.headers.set('Authorization', value.none_)
	url := a.root + '/auth/token'
	credentials := dict({
		'login':    v(username)
		'password': v(password)
	})

	// upstream's request() adds it to the dict that it gets, and it stays there
	a.headers.set('Content-Type', 'application/json')
	response := a.extractor.request(url,
		method:  'POST'
		headers: a.headers
		json:    credentials
		fatal:   .no
	)!
	data := response.json()!

	if response.status >= 400 || !data.get('success').truthy() {
		message := data.get('error')
		return exception.authentication(if message.truthy() { message.str() } else { '' })
	}
	return v('Bearer ' + data.at('access_token')!.str())
}

fn (mut a SankakuAPI) call(endpoint string, params Value) !Value {
	url := a.root + endpoint
	for _ in 0 .. 5 {
		a.authenticate()!
		response := a.extractor.request(url,
			params:  params
			headers: a.headers
			fatal:   .none_
		)!

		if response.status == 429 {
			until := response.headers.get_or('X-RateLimit-Reset', '')
			if until == '' && response.content()!.bytestr().contains('_tags-explicit-limit') {
				return exception.authorization('Search tag limit exceeded')
			}
			a.extractor.wait(
				until:   v(until)
				seconds: if until != '' { 0 } else { 600 }
			)!
			continue
		}

		data := response.json()!
		if !data.get_or('success', true).truthy() {
			code := data.get('code')
			if code.truthy() {
				name := code.as_str('endswith')!
				if ['unauthorized', 'invalid-token', 'invalid_token'].any(name.ends_with(it)) {
					a.extractor.cache_update('sankaku._authenticate_impl-${a.username}',
						value.none_)
					continue
				}
			}
			if !code.is_str() {
				return exception.abort('None')
			}
			_, _, reason := text.rpartition(code.s, '__')
			return exception.abort("'${reason.replace('-', ' ').replace('_', ' ')}'")
		}
		return data
	}
	return value.none_
}

fn (mut a SankakuAPI) pagination(endpoint string, params Value, emit Emit) ! {
	params.set('lang', 'en')
	params.set('limit', a.extractor.per_page.str())
	refresh := a.extractor.config('refresh', v(false)).truthy()

	mut offset := 0
	mut expires := i64(0)
	for {
		data := a.call(endpoint, params)!
		posts := data.at('data')!.iter()!

		if refresh {
			mut expired := false
			for post in posts#[offset..] {
				if expires == 0 {
					url := post.at('file_url')!
					if url.truthy() {
						expires = text.parse_int(text.extr(url.str(), 'e=', '&')) - 60
					}
				}

				if 0 < expires && f64(expires) <= dt.time() {
					a.extractor.log.debug('Refreshing download URLs')
					expired = true
					break
				}

				offset++
				emit(post)!
			}

			expires = 0
			if expired {
				continue
			}
			offset = 0
		} else {
			for post in posts {
				emit(post)!
			}
		}

		next := data.at('meta', 'next')!
		params.set('next', next)
		if !next.truthy() {
			return
		}
	}
}
