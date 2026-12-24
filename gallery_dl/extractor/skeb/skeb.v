// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://skeb.jp/
module skeb

import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?skeb\.jp'

// site is what the classes have in common.
const site = Class{
	category:      'skeb'
	directory_fmt: ['{category}', '{creator[screen_name]}']
	filename_fmt:  '{post_num}_{file_id}.{extension}'
	archive_fmt:   '{post_num}_{_file_id}_{content_category}'
	root:          'https://skeb.jp'
}

pub const classes = [
	Class{
		...site
		name:        'SkebPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/@([^/?#]+)/works/(\d+)'
		example:     'https://skeb.jp/@USER/works/123'
		new:         fn () Site {
			return &SkebPost{}
		}
	},
	Class{
		...site
		name:        'SkebWorksExtractor'
		subcategory: 'works'
		pattern:     base_pattern + '/@([^/?#]+)/works'
		example:     'https://skeb.jp/@USER/works'
		new:         fn () Site {
			return &SkebWorks{}
		}
	},
	Class{
		...site
		name:        'SkebSentrequestsExtractor'
		subcategory: 'sentrequests'
		pattern:     base_pattern + '/@([^/?#]+)/sent[ _-]?requests'
		example:     'https://skeb.jp/@USER/sentrequests'
		new:         fn () Site {
			return &SkebSentrequests{}
		}
	},
	Class{
		...site
		name:        'SkebUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + '/@([^/?#]+)/?\$'
		example:     'https://skeb.jp/@USER'
		new:         fn () Site {
			return &SkebUser{}
		}
	},
	Class{
		...site
		name:        'SkebSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search\?q=([^&#]+)'
		example:     'https://skeb.jp/search?q=QUERY'
		new:         fn () Site {
			return &SkebSearch{}
		}
	},
	Class{
		...site
		name:        'SkebFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/@([^/?#]+)/following_creators'
		example:     'https://skeb.jp/@USER/following_creators'
		new:         fn () Site {
			return &SkebFollowing{}
		}
	},
	Class{
		...site
		name:        'SkebFollowingUsersExtractor'
		subcategory: 'following-users'
		pattern:     base_pattern + '/following_users'
		example:     'https://skeb.jp/following_users'
		new:         fn () Site {
			return &SkebFollowingUsers{}
		}
	},
]

// Skeb is the base of the skeb extractors.
struct Skeb {
	extractor.Extractor
mut:
	thumbnails bool
	article    bool
	headers    map[string]string
}

// PostsSite is a site whose items() is post_items().
interface PostsSite {
	Site
mut:
	skeb() &Skeb
	// posts emits the user name and number of posts.
	posts(emit Emit) !
	// metadata returns additional metadata.
	metadata() !Value
}

// UsersSite is a site whose items() is user_items().
interface UsersSite {
	Site
mut:
	users(emit Emit) !
}

fn (mut x Skeb) skeb() &Skeb {
	return unsafe { &x }
}

fn (mut x Skeb) init() ! {
	x.thumbnails = x.config('thumbnails', v(false)).truthy()
	x.article = x.config('article', v(false)).truthy()
	x.headers = {
		'Accept': 'application/json, text/plain, */*'
	}

	if !x.session.headers.has('Authorization') {
		x.headers['Authorization'] = 'Bearer null'
	}

	x.handle_429 = fn [mut x] (mut response http.Response) !bool {
		if response.cookies.has('request_key') {
			return true
		}

		request_key := text.extr(response.text(), 'request_key=', ';')
		if request_key != '' {
			x.cookies.set('request_key', request_key, 'skeb.jp')
			return true
		}
		return false
	}
}

// post_items is SkebExtractor.items().
fn post_items(mut s PostsSite) ! {
	mut x := s.skeb()
	metadata := s.metadata()!
	s.posts(fn [mut x, metadata] (item Value) ! {
		user_name := item.idx(0)!.str()
		post_num := item.idx(1)!.str()
		response, post := x.get_post_data(user_name, post_num) or {
			x.log.error('@${user_name}/${post_num}: ${exception.name(err)}: ${err.msg()}')
			return
		}
		if metadata.truthy() {
			post.update(metadata)
		}

		files := x.get_files_from_post(response)!
		post.set('count', files.len)
		x.yield_directory(post)!
		for i, file in files {
			post.set('num', i + 1)
			post.update(file)
			url := file.at('file_url')!.str()
			x.yield_url(url, text.nameext_from_url(url, post))!
		}
	})!
}

// user_items is SkebExtractor.items_users().
fn user_items(mut s UsersSite) ! {
	mut x := s.base()
	base := x.root + '/@'
	s.users(fn [mut x, base] (user Value) ! {
		user.set('_extractor', 'SkebUserExtractor')
		x.yield_queue(base + user.at('screen_name')!.to_str()!, user)!
	})!
}

fn (mut x Skeb) metadata() !Value {
	return value.none_
}

fn (mut x Skeb) pagination(url string, params Value, emit Emit) ! {
	mut offset := 0
	params.set('offset', offset)

	for {
		posts := x.request_json(url, params: params, headers: x.headers)!

		for post in posts.iter()! {
			user_name, post_num := split_path(post)!

			if post.get('private').truthy() {
				x.log.debug('Skipping @${user_name}/${post_num} (private)')
				continue
			}
			// V bug: https://github.com/vlang/v/issues/35907
			emit(v([v(user_name), v(post_num)]))!
		}

		if posts.len() < 30 {
			return
		}
		offset += 30
		params.set('offset', offset)
	}
}

// split_path is the user name and number in the path of a post: '/@USER/works/123'.
fn split_path(post Value) !(string, string) {
	parts := post.at('path')!.as_str('split')!.split('/')
	if parts.len < 4 {
		return value.new_error('IndexError', 'list index out of range')
	}
	return value.slice(parts[1], 1), parts[3]
}

fn (mut x Skeb) pagination_users(endpoint string, params Value, emit Emit) ! {
	url := '${x.root}/api${endpoint}'
	limit := 90
	mut offset := 0
	params.set('offset', offset)
	params.set('limit', limit)

	for {
		data := x.request_json(url, params: params, headers: x.headers)!
		for user in data.iter()! {
			emit(user)!
		}

		if data.len() < limit {
			return
		}
		offset += limit
		params.set('offset', offset)
	}
}

// get_post_data is the response for a post, and its metadata.
fn (mut x Skeb) get_post_data(user_name string, post_num string) !(Value, Value) {
	url := '${x.root}/api/users/${user_name}/works/${post_num}'
	resp := x.request_json(url, headers: x.headers)!
	creator := resp.at('creator')!
	post := value.dict({
		'post_id':           resp.at('id')!
		'post_num':          v(post_num)
		'post_url':          v(x.root + resp.at('path')!.to_str()!)
		'body':              resp.at('body')!
		'source_body':       resp.at('source_body')!
		'translated_body':   resp.at('translated')!
		'nsfw':              resp.at('nsfw')!
		'anonymous':         resp.at('anonymous')!
		'tags':              resp.at('tag_list')!
		'genre':             resp.at('genre')!
		'thanks':            resp.at('thanks')!
		'source_thanks':     resp.at('source_thanks')!
		'translated_thanks': resp.at('translated_thanks')!
		'creator':           user_data(creator)!
	})
	if !resp.at('anonymous')!.truthy() && resp.has('client') {
		post.set('client', user_data(resp.at('client')!)!)
	}
	return resp, post
}

fn user_data(user Value) !Value {
	return value.dict({
		'id':          user.at('id')!
		'name':        user.at('name')!
		'screen_name': user.at('screen_name')!
		'avatar_url':  user.at('avatar_url')!
		'header_url':  user.at('header_url')!
	})
}

fn (mut x Skeb) get_files_from_post(resp Value) ![]Value {
	mut files := []Value{}

	if x.thumbnails && resp.has('og_image_url') {
		files << value.dict({
			'content_category': v('thumb')
			'file_id':          v('thumb')
			'_file_id':         v(resp.at('id')!.str() + 't')
			'file_url':         resp.at('og_image_url')!
		})
	}

	if x.article && resp.has('article_image_url') {
		url := resp.at('article_image_url')!
		if url.truthy() {
			files << value.dict({
				'content_category': v('article')
				'file_id':          v('article')
				'_file_id':         v(resp.at('id')!.str() + 'a')
				'file_url':         url
			})
		}
	}

	for preview in resp.at('previews')!.iter()! {
		info := preview.at('information')!
		files << value.dict({
			'content_category': v('preview')
			'file_id':          preview.at('id')!
			'_file_id':         preview.at('id')!
			'file_url':         preview.at('url')!
			'original':         value.dict({
				'width':      info.at('width')!
				'height':     info.at('height')!
				'byte_size':  info.at('byte_size')!
				'duration':   info.at('duration')!
				'frame_rate': info.get('frame_rate')
				'software':   info.at('software')!
				'extension':  info.at('extension')!
				'is_movie':   info.at('is_movie')!
				'transcoder': info.at('transcoder')!
			})
		})
	}

	return files
}

// SkebPost is for a single skeb post.
struct SkebPost {
	Skeb
}

fn (mut x SkebPost) items() ! {
	post_items(mut x)!
}

fn (mut x SkebPost) posts(emit Emit) ! {
	emit(v(x.groups))!
}

// SkebWorks is for a skeb user's works.
struct SkebWorks {
	Skeb
}

fn (mut x SkebWorks) items() ! {
	post_items(mut x)!
}

fn (mut x SkebWorks) posts(emit Emit) ! {
	url := '${x.root}/api/users/${x.group(0)}/works'
	params := value.dict({
		'role': v('creator')
		'sort': v('date')
	})
	x.pagination(url, params, emit)!
}

// SkebSentrequests is for a skeb user's sent requests.
struct SkebSentrequests {
	Skeb
}

fn (mut x SkebSentrequests) items() ! {
	post_items(mut x)!
}

fn (mut x SkebSentrequests) posts(emit Emit) ! {
	url := '${x.root}/api/users/${x.group(0)}/works'
	params := value.dict({
		'role': v('client')
		'sort': v('date')
	})
	x.pagination(url, params, emit)!
}

// SkebUser is for a skeb user profile.
struct SkebUser {
	Skeb
}

fn (mut x SkebUser) items() ! {
	default := if x.config('sent-requests', v(false)).truthy() {
		['works', 'sentrequests']
	} else {
		['works']
	}

	base := '${x.root}/@${x.group(0)}/'
	x.dispatch_extractors([
		['SkebWorksExtractor', base + 'works'],
		['SkebSentrequestsExtractor', base + 'sentrequests'],
	], default: default)!
}

// SkebSearch is for skeb search results.
struct SkebSearch {
	Skeb
}

fn (mut x SkebSearch) items() ! {
	post_items(mut x)!
}

fn (mut x SkebSearch) metadata() !Value {
	return value.dict({
		'search_tags': v(text.unquote(x.group(0)))
	})
}

fn (mut x SkebSearch) posts(emit Emit) ! {
	mut token := x.config('token').or_(v('')).str()
	if token == '' {
		token = x.session.headers.get_or('Authorization', '')
	}
	if token == '' {
		token = x.session.headers.get_or('X-Auth-Token', '')
	}
	if token == '' {
		return exception.auth_required(["'Authorization' or 'X-Auth-Token' header"],
			resource: 'search results'
		)
	}
	if token.starts_with('Bearer ') {
		token = token[7..]
	}

	option := x.config('filters')
	filters := if option.is_none() {
		'genre:art OR genre:voice OR genre:novel OR genre:video OR genre:music OR genre:correction'
	} else if !option.is_str() {
		option.iter()!.map(it.str()).join(' OR ')
	} else {
		option.s
	}

	url := 'https://hb1jt3kre9-2.algolianet.com/1/indexes/*/queries'
	params := value.dict({
		'x-algolia-agent': v('Algolia for JavaScript (4.26.0); Browser')
	})
	mut headers := {
		'x-algolia-api-key':        token
		'x-algolia-application-id': 'HB1JT3KRE9'
	}

	mut pnum := 0
	pams := 'hitsPerPage=40&filters=${text.quote(filters)}&page='

	request := value.dict({
		'indexName': v('Request')
		'query':     v(text.unquote(x.group(0)))
		'params':    v(pams + pnum.str())
	})
	data := value.dict({
		'requests': v([request])
	})

	for {
		headers['x-algolia-api-key'] = x.cache('skeb._api_key-${token}', fn [mut x, token] () !Value {
			return x.api_key(token)!
		},
			exp: 3600
			mem: false
		)!.str()
		result := x.request_json(url,
			method:  'POST'
			params:  params
			headers: headers
			json:    data
		)!.at('results')!.idx(0)!

		for post in result.at('hits')!.iter()! {
			user_name, post_num := split_path(post)!
			// V bug: https://github.com/vlang/v/issues/35907
			emit(v([v(user_name), v(post_num)]))!
		}

		if v(pnum).compare(result.at('nbPages')!)! >= 0 {
			break
		}
		pnum++
		request.set('params', pams + pnum.str())
	}
}

fn (mut x SkebSearch) api_key(token string) !Value {
	url := x.root + '/api/v2/searches/token'
	headers := {
		'Accepz':           'application/json, text/plain, */*'
		'X-Auth-Token':     token
		'X-Requested-With': 'XMLHttpRequest'
	}
	x.log.info("Requesting 'algolia' API key")
	return x.request_json(url, method: 'POST', headers: headers)!.at('token')!
}

// SkebFollowing is for all creators followed by a skeb user.
struct SkebFollowing {
	Skeb
}

fn (mut x SkebFollowing) items() ! {
	user_items(mut x)!
}

fn (mut x SkebFollowing) users(emit Emit) ! {
	endpoint := '/users/${x.group(0)}/following_creators'
	params := value.dict({
		'sort': v('date')
	})
	x.pagination_users(endpoint, params, emit)!
}

// SkebFollowingUsers is for your followed users.
struct SkebFollowingUsers {
	Skeb
}

fn (mut x SkebFollowingUsers) items() ! {
	user_items(mut x)!
}

fn (mut x SkebFollowingUsers) users(emit Emit) ! {
	endpoint := '/following_users'
	x.pagination_users(endpoint, value.new_dict(), emit)!
}
