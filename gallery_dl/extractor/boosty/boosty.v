// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.boosty.to/
module boosty

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?boosty\.to'

// site is what the classes have in common.
const site = Class{
	category:       'boosty'
	directory_fmt:  ['{category}', '{user[blogUrl]} ({user[id]})',
		'{post[date]:%Y-%m-%d} {post[int_id]}']
	filename_fmt:   '{num:>02} {file[id]}.{extension}'
	archive_fmt:    '{file[id]}'
	root:           'https://www.boosty.to'
	cookies_domain: '.boosty.to'
}

pub const classes = [
	Class{
		...site
		name:        'BoostyUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/([^/?#]+)(?:\?([^#]+))?$'
		example:     'https://boosty.to/USER'
		new:         fn () Site {
			return &BoostyUser{}
		}
	},
	Class{
		...site
		name:          'BoostyMediaExtractor'
		subcategory:   'media'
		directory_fmt: ['{category}', '{user[blogUrl]} ({user[id]})', 'media']
		filename_fmt:  '{post[id]}_{num}.{extension}'
		pattern:       base_pattern + r'/([^/?#]+)/media/([^/?#]+)(?:\?([^#]+))?'
		example:       'https://boosty.to/USER/media/all'
		new:           fn () Site {
			return &BoostyMedia{}
		}
	},
	Class{
		...site
		name:        'BoostyFeedExtractor'
		subcategory: 'feed'
		pattern:     base_pattern + r'/(?:\?([^#]+))?(?:$|#)'
		example:     'https://boosty.to/'
		new:         fn () Site {
			return &BoostyFeed{}
		}
	},
	Class{
		...site
		name:        'BoostyPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/([^/?#]+)/posts/([0-9a-f-]+)'
		example:     'https://boosty.to/USER/posts/01234567-89ab-cdef-0123-456789abcd'
		new:         fn () Site {
			return &BoostyPost{}
		}
	},
	Class{
		...site
		name:        'BoostyFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/app/settings/subscriptions'
		example:     'https://boosty.to/app/settings/subscriptions'
		new:         fn () Site {
			return &BoostyFollowing{}
		}
	},
	Class{
		...site
		name:          'BoostyDirectMessagesExtractor'
		subcategory:   'direct-messages'
		directory_fmt: ['{category}', '{user[blogUrl]} ({user[id]})', 'Direct Messages']
		pattern:       base_pattern + r'/app/messages/?\?dialogId=(\d+)'
		example:       'https://boosty.to/app/messages?dialogId=12345'
		new:           fn () Site {
			return &BoostyDirectMessages{}
		}
	},
]

// Boosty is the base of the boosty extractors.
struct Boosty {
	extractor.Extractor
mut:
	api          &BoostyAPI = unsafe { nil }
	user         Value // None before it is requested, and False without the option 'metadata'
	only_allowed bool
	only_bought  bool
	videos       []string
}

// PostSite is a site whose items() is post_items().
interface PostSite {
	Site
mut:
	boosty() &Boosty
	// posts emits the JSON content of all relevant posts.
	posts(emit Emit) !
}

fn (mut x Boosty) boosty() &Boosty {
	return unsafe { &x }
}

fn (mut x Boosty) init() ! {
	x.api = new_api(mut x)

	x.user = if x.config('metadata').truthy() { value.none_ } else { v(false) }
	x.only_allowed = x.config('allowed', v(true)).truthy()
	x.only_bought = x.config('bought').truthy()

	videos := x.config('videos')
	if videos.is_none() || videos.truthy() {
		x.videos = if videos.is_str() {
			videos.s.split(',')
		} else if videos.is_list() {
			videos.strings()
		} else {
			// ultra_hd: 2160p
			//  quad_hd: 1440p
			//  full_hd: 1080p
			//     high:  720p
			//   medium:  480p
			//      low:  360p
			//   lowest:  240p
			//     tiny:  144p
			['ultra_hd', 'quad_hd', 'full_hd', 'high', 'medium', 'low', 'lowest', 'tiny']
		}
	}
}

// post_items is BoostyExtractor.items().
fn post_items(mut s PostSite) ! {
	mut x := s.boosty()
	headers := x.api.headers.copy()
	headers.delete('Accept')

	s.posts(fn [mut x, headers] (post Value) ! {
		if !post.get('hasAccess').truthy() {
			x.log.warning('Not allowed to access post ${post.at('id')!}')
			return
		}

		files := x.extract_files(post)!
		if x.user.truthy() {
			post.set('user', x.user)
		}
		data := dict({
			'post':          post
			'user':          post.pop('user')
			'count':         v(files.len)
			'_http_headers': headers
		})

		x.yield_files(files, data)!
	})!
}

fn (mut x Boosty) yield_files(files []Value, data Value) ! {
	x.yield_directory(data)!
	for i, file in files {
		data.set('num', i + 1)
		data.set('file', file)
		url := file.at('url')!.str()
		x.yield_url(url, text.nameext_from_url(url, data))!
	}
}

fn (mut x Boosty) extract_files(post Value) ![]Value {
	mut files := []Value{}
	content := new_list()
	links := new_list()
	post.set('content', content)
	post.set('links', links)

	if post.has('createdAt') {
		post.set('date', dt.parse_ts(post.at('createdAt')!))
	}

	for block in post.at('data')!.iter()! {
		if file := x.extract_block(post, block, content, links) {
			if file.is_dict() {
				files << file
			}
		} else {
			x.log.debug('${exception.name(err)}: ${err.msg()}')
		}
	}

	post.delete('data')
	return files
}

// extract_block is the file of a block, or None if it has none.
fn (mut x Boosty) extract_block(post Value, block Value, content Value, links Value) !Value {
	type_ := block.at('type')!.str()
	match type_ {
		'text' {
			if block.at('modificator')! == v('BLOCK_END') {
				return value.none_
			}
			c := util.json_loads(block.at('content')!.to_str()!)!
			content.push(c.idx(0)!)
		}
		'image' {
			return update_url(post, block)!
		}
		'ok_video' {
			if x.videos.len == 0 {
				x.log.debug('${post.at('id')!}: Skipping video ${block.at('id')!}')
				return value.none_
			}
			mut fmts := map[string]Value{}
			for format in block.at('playerUrls')!.iter()! {
				if format.at('url')!.truthy() {
					fmts[format.at('type')!.str()] = format.at('url')!
				}
			}
			formats := x.videos.filter(it in fmts).map(fmts[it] or { value.none_ })
			if formats.len > 0 {
				block.set('url', formats[0])
				block.set('_fallback', formats[1..].clone())
				return block
			}
			x.log.warning('${post.at('id')!}: Found no suitable video format for ${block.at('id')!}')
		}
		'link' {
			url := block.at('url')!
			links.push(url)
			content.push(url)
		}
		'audio_file' {
			return update_url(post, block)!
		}
		'file' {
			return update_url(post, block)!
		}
		'smile' {
			content.push(':' + block.at('name')!.to_str()! + ':')
		}
		else {
			x.log.debug("${post.at('id')!}: Unsupported data type '${type_}'")
		}
	}
	return value.none_
}

fn update_url(post Value, block Value) !Value {
	mut url := block.at('url')!.to_str()!
	mut sep := if url.contains('?') { '&' } else { '?' }

	signed_query := post.get('signedQuery')
	if signed_query.truthy() {
		url += sep + value.slice(signed_query.str(), 1)
		sep = '&'
	}

	migrated := post.get('isMigrated')
	if !migrated.is_none() {
		url += sep + 'is_migrated=' + text.lower(migrated.str())
	}

	block.set('url', url)
	return block
}

// BoostyUser is for boosty.to user profiles.
struct BoostyUser {
	Boosty
}

fn (mut x BoostyUser) items() ! {
	post_items(mut x)!
}

fn (mut x BoostyUser) posts(emit Emit) ! {
	user := x.group(0)
	params := text.parse_query(x.group(1))
	if x.user.is_none() {
		x.user = x.api.user(user)!
	}
	x.api.blog_posts(user, params, emit)!
}

// BoostyMedia is for boosty.to user media.
struct BoostyMedia {
	Boosty
}

fn (mut x BoostyMedia) items() ! {
	post_items(mut x)!
}

fn (mut x BoostyMedia) posts(emit Emit) ! {
	user, media := x.group(0), x.group(1)
	params := text.parse_query(x.group(2))
	x.user = x.api.user(user)!
	x.api.blog_media_album(user, media, params, emit)!
}

// BoostyFeed is for your boosty.to subscription feed.
struct BoostyFeed {
	Boosty
}

fn (mut x BoostyFeed) items() ! {
	post_items(mut x)!
}

fn (mut x BoostyFeed) posts(emit Emit) ! {
	params := text.parse_query(x.group(0))
	x.api.feed_posts(params, emit)!
}

// BoostyPost is for boosty.to posts.
struct BoostyPost {
	Boosty
}

fn (mut x BoostyPost) items() ! {
	post_items(mut x)!
}

fn (mut x BoostyPost) posts(emit Emit) ! {
	user, post_id := x.group(0), x.group(1)
	if x.user.is_none() {
		x.user = x.api.user(user)!
	}
	emit(x.api.post(user, post_id)!)!
}

// BoostyFollowing is for your boosty.to subscribed users.
struct BoostyFollowing {
	Boosty
}

fn (mut x BoostyFollowing) items() ! {
	x.api.user_subscriptions(new_dict(), fn [mut x] (user Value) ! {
		url := '${x.root}/${user.at('blog', 'blogUrl')!}'
		user.set('_extractor', 'BoostyUserExtractor')
		x.yield_queue(url, user)!
	})!
}

// BoostyDirectMessages is for boosty.to direct messages.
struct BoostyDirectMessages {
	Boosty
}

// items emits direct messages from a given dialog ID.
fn (mut x BoostyDirectMessages) items() ! {
	dialog_id := x.group(0)
	response := x.api.dialog(dialog_id)!
	signed_query := response.get('signedQuery')

	messages := response.at('messages', 'data') or { return }
	first := messages.idx(0) or { return }
	offset := first.at('id') or { return }

	user := x.chatmate(response) or { value.none_ }

	yield_message := fn [mut x, signed_query, user] (message Value) ! {
		message.set('signedQuery', signed_query)
		files := x.extract_files(message)!
		data := dict({
			'post':  message
			'user':  user
			'count': v(files.len)
		})

		x.yield_files(files, data)!
	}

	messages.reverse()
	for message in messages.arr() {
		yield_message(message)!
	}
	x.api.dialog_messages(dialog_id, 300, offset, yield_message)!
}

fn (mut x BoostyDirectMessages) chatmate(response Value) !Value {
	return x.api.user(response.at('chatmate', 'url')!.to_str()!)!
}

// BoostyAPI is an interface for the Boosty API.
@[heap]
struct BoostyAPI {
	root    string = 'https://api.boosty.to'
	headers Value
mut:
	extractor &Boosty
}

fn new_api(mut x Boosty) &BoostyAPI {
	headers := dict({
		'Accept': v('application/json, text/plain, */*')
		'Origin': v(x.root)
	})

	mut access_token := ''
	mut auth := x.cookies.get_or('auth', '', '.boosty.to')
	if auth != '' {
		auth = text.unquote(auth)
		access_token = text.extr(auth, '"accessToken":"', '"')
		expires := text.extr(auth, '"expiresAt":', ',')
		if expires != '' {
			if f64(text.parse_int(expires)) < dt.time() * 1000 {
				x.log.warning("'auth' cookie tokens expired")
			}
		}
	}
	if access_token != '' {
		headers.set('Authorization', 'Bearer ' + access_token)
	}
	return &BoostyAPI{
		extractor: x.boosty()
		headers:   headers
	}
}

fn (mut a BoostyAPI) blog_posts(username string, params_web Value, emit Emit) ! {
	endpoint := '/v1/blog/${username}/post/'
	params := merge_params(params_web, dict({
		'limit':          v('5')
		'offset':         value.none_
		'comments_limit': v('2')
		'reply_limit':    v('1')
	}))
	a.pagination(endpoint, params, emit)!
}

fn (mut a BoostyAPI) blog_media_album(username string, type_ string, params_web Value, emit Emit) ! {
	endpoint := '/v1/blog/${username}/media_album/'
	params := merge_params(params_web, dict({
		'type':     v(type_.trim_right('s'))
		'limit':    v('15')
		'limit_by': v('media')
		'offset':   value.none_
	}))
	a.pagination(endpoint, params, emit, media: true)!
}

fn transform_media_posts(data Value) ![]Value {
	mut posts := []Value{}

	for obj in data.at('mediaPosts')!.iter()! {
		post := obj.at('post')!
		post.set('data', obj.at('media')!)
		posts << post
	}

	return posts
}

fn (mut a BoostyAPI) post(username string, post_id string) !Value {
	endpoint := '/v1/blog/${username}/post/${post_id}'
	return a.call(endpoint, value.none_)!
}

fn (mut a BoostyAPI) feed_posts(params_web Value, emit Emit) ! {
	endpoint := '/v1/feed/post/'
	params := merge_params(params_web, dict({
		'limit':          v('5')
		'offset':         value.none_
		'comments_limit': v('2')
	}))
	if !params.has('only_allowed') && a.extractor.only_allowed {
		params.set('only_allowed', 'true')
	}
	if !params.has('only_bought') && a.extractor.only_bought {
		params.set('only_bought', 'true')
	}
	a.pagination(endpoint, params, emit, key: 'posts')!
}

fn (mut a BoostyAPI) user(username string) !Value {
	endpoint := '/v1/blog/' + username
	user := a.call(endpoint, value.none_)!
	user.set('id', user.at('owner', 'id')!)
	return user
}

fn (mut a BoostyAPI) user_subscriptions(params_web Value, emit Emit) ! {
	endpoint := '/v1/user/subscriptions'
	params := merge_params(params_web, dict({
		'limit':       v('30')
		'with_follow': v('true')
		'offset':      value.none_
	}))
	a.pagination_users(endpoint, params, emit)!
}

const web_to_api = {
	'isOnlyAllowedPosts': 'is_only_allowed'
	'postsTagsIds':       'tags_ids'
	'postsFrom':          'from_ts'
	'postsTo':            'to_ts'
}

fn merge_params(params_web Value, params_api Value) Value {
	for name, val in params_web.items() {
		params_api.set(web_to_api[name] or { name }, val)
	}
	return params_api
}

fn (mut a BoostyAPI) call(endpoint string, params Value) !Value {
	url := a.root + endpoint

	for {
		response := a.extractor.request(url,
			params:          params
			headers:         a.headers
			fatal:           .none_
			allow_redirects: false
		)!

		if response.status < 300 {
			return response.json()!
		} else if response.status < 400 {
			return exception.authentication('Invalid API access token')
		} else if response.status == 429 {
			a.extractor.wait(seconds: 600)!
		} else {
			a.extractor.log.debug(response.text())
			return exception.abort('API request failed')
		}
	}
	return value.none_
}

@[params]
struct PaginationArgs {
	media bool   // whether to transform the data with transform_media_posts()
	key   string // of the posts; '' when they are the data itself
}

fn (mut a BoostyAPI) pagination(endpoint string, params Value, emit Emit, p PaginationArgs) ! {
	if !params.has('is_only_allowed') && a.extractor.only_allowed {
		params.set('only_allowed', 'true')
		params.set('is_only_allowed', 'true')
	}

	for {
		data := a.call(endpoint, params)!

		posts := if p.media {
			transform_media_posts(data.at('data')!)!
		} else if p.key != '' {
			data.at('data', p.key)!.iter()!
		} else {
			data.at('data')!.iter()!
		}
		for post in posts {
			emit(post)!
		}

		extra := data.at('extra')!
		if extra.get('isLast').truthy() {
			return
		}
		offset := extra.get('offset')
		if !offset.truthy() {
			return
		}
		params.set('offset', offset)
	}
}

fn (mut a BoostyAPI) pagination_users(endpoint string, params Value, emit Emit) ! {
	for {
		data := a.call(endpoint, params)!

		for user in data.at('data')!.iter()! {
			emit(user)!
		}

		offset := data.at('offset')!.to_int()!.int() + data.at('limit')!.to_int()!.int()
		if offset > data.at('total')!.to_int()!.int() {
			return
		}
		params.set('offset', offset)
	}
}

fn (mut a BoostyAPI) dialog(dialog_id string) !Value {
	endpoint := '/v1/dialog/' + dialog_id
	return a.call(endpoint, value.none_)!
}

fn (mut a BoostyAPI) dialog_messages(dialog_id string, limit int, offset Value, emit Emit) ! {
	endpoint := '/v1/dialog/${dialog_id}/message/'
	params := dict({
		'limit':   v(limit)
		'reverse': v('true')
		'offset':  offset
	})
	a.pagination_dialog(endpoint, params, emit)!
}

fn (mut a BoostyAPI) pagination_dialog(endpoint string, params Value, emit Emit) ! {
	for {
		data := a.call(endpoint, params)!

		for message in data.at('data')!.iter()! {
			emit(message)!
		}

		extra := data.at('extra') or { break }
		if extra.get('isLast').truthy() {
			break
		}
		offset := extra.at('offset') or { break }
		params.set('offset', offset)
		if !offset.truthy() {
			break
		}
	}
}
