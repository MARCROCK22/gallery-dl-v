// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://scrolller.com/
module scrolller

import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?scrolller\.com'

// site is what the classes have in common.
const site = Class{
	category:         'scrolller'
	directory_fmt:    ['{category}', '{subredditTitle}']
	filename_fmt:     '{id}{num:?_//>03}{title:? //[:230]}.{extension}'
	archive_fmt:      '{id}_{num}'
	root:             'https://scrolller.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'ScrolllerSubredditExtractor'
		subcategory: 'subreddit'
		pattern:     base_pattern + r'(/r/[^/?#]+)(?:/?\?([^#]+))?'
		example:     'https://scrolller.com/r/SUBREDDIT'
		new:         fn () Site {
			return &ScrolllerSubreddit{}
		}
	},
	Class{
		...site
		name:          'ScrolllerUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', 'User', '{reddit_posted_by}']
		pattern:       base_pattern + r'/reddit-user/([^/?#]+)(?:/?\?([^#]+))?'
		example:       'https://scrolller.com/reddit-user/USER'
		new:           fn () Site {
			return &ScrolllerUser{}
		}
	},
	Class{
		...site
		name:        'ScrolllerFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/following'
		example:     'https://scrolller.com/following'
		new:         fn () Site {
			return &ScrolllerFollowing{}
		}
	},
	Class{
		...site
		name:        'ScrolllerPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/(?!r/|following\$)([^/?#]+)'
		example:     'https://scrolller.com/TITLE-SLUG-a1b2c3d4f5'
		new:         fn () Site {
			return &ScrolllerPost{}
		}
	},
]

// ScrolllerSite is what ScrolllerExtractor.items() calls.
interface ScrolllerSite {
	Site
mut:
	extract_files(post Value) ![]Value
	posts(emit Emit) !
}

struct Scrolller {
	extractor.Extractor
mut:
	auth_token Value
}

// post_items is ScrolllerExtractor.items().
fn post_items(mut s ScrolllerSite) ! {
	mut x := s.base()
	s.login()!

	s.posts(fn [mut x, mut s] (post Value) ! {
		files := s.extract_files(post)!
		post.set('count', files.len)

		x.yield_directory(post)!
		for file in files {
			url := file.at('url')!.str()
			post.update(file)
			x.yield_url(url, text.nameext_from_url(url, post))!
		}
	})!
}

fn (mut x Scrolller) extract_files(post Value) ![]Value {
	if !post.is_dict() {
		return value.new_error('AttributeError', "'${post.type_name()}' object has no attribute 'pop'")
	}
	album := post.pop('albumContent')
	if !album.truthy() {
		sources := post.get('mediaSources')
		if !sources.truthy() {
			x.log.warning('${post.get('id')}: No media files')
			return []Value{}
		}
		src := best_source(sources)!
		src.set('num', 0)
		return [src]
	}

	mut files := []Value{}
	for i, media in album.iter()! {
		num := i + 1
		sources := media.get('mediaSources')
		if !sources.truthy() {
			x.log.warning('${post.get('id')}/${num}: Missing media file')
			continue
		}
		src := best_source(sources)!
		src.set('num', num)
		files << src
	}
	return files
}

fn (mut x Scrolller) login() ! {
	username, password := x.get_auth_info()!
	if username != '' {
		x.auth_token = x.cache('scrolller._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		}, exp: 28 * 86400, mem: false)!
	}
}

fn (mut x Scrolller) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	variables := v({
		'username': username
		'password': password
	})

	data := x.request_graphql('LoginQuery', variables, false) or {
		if exc := exception.get(err) {
			if exc.kind.is_a(.http) && exc.status == 403 {
				return exception.authentication()
			}
		}
		return err
	}

	return data.at('login', 'token')!
}

fn (mut x Scrolller) request_graphql(opname string, variables Value, admin bool) !Value {
	mut headers := {
		'Content-Type':   ''
		'Origin':         x.root
		'Sec-Fetch-Dest': 'empty'
		'Sec-Fetch-Mode': 'cors'
		'Sec-Fetch-Site': 'same-site'
	}
	data := value.dict({
		'query':         v(graphql[opname])
		'variables':     variables
		'authorization': x.auth_token
	})

	mut url := ''
	if admin {
		url = 'https://api.scrolller.com/admin'
		headers['Content-Type'] = 'application/json'
	} else {
		url = 'https://api.scrolller.com/api/v2/graphql'
		headers['Content-Type'] = 'text/plain;charset=UTF-8'
	}

	return x.request_json(url, method: 'POST', headers: headers, data: v(util.json_dumps(data)))!.at('data')!
}

// pagination emits the items of `first`, if it has any, and those of the following requests.
fn (mut x Scrolller) pagination(opname string, variables Value, first Value, emit Emit) ! {
	mut data := first
	if !data.get('items').truthy() {
		data = x.request_graphql(opname, variables, true)!
	}

	for {
		for !data.has('items') {
			if !data.is_dict() {
				return value.new_error('TypeError', "argument of type '${data.type_name()}' is not iterable")
			}
			values := data.values()
			if values.len == 0 {
				return value.new_error('KeyError', 'popitem(): dictionary is empty')
			}
			data = values.last()
		}
		for item in data.at('items')!.iter()! {
			emit(item)!
		}

		if !data.at('iterator')!.truthy() {
			return
		}
		variables.set('iterator', data.at('iterator')!)

		data = x.request_graphql(opname, variables, true)!
	}
}

// best_source is the widest of the sources, and one that is not optimized if there are several.
fn best_source(sources Value) !Value {
	list := sources.iter()!
	mut best := list[0]
	mut key := sort_key(best)!
	for src in list[1..] {
		k := sort_key(src)!
		if k.compare(key)! > 0 {
			best, key = src, k
		}
	}
	return best
}

fn sort_key(src Value) !Value {
	return value.tuple([src.at('width')!, v(!src.at('isOptimized')!.truthy())])
}

// ScrolllerSubreddit is for media from a scrolller subreddit.
struct ScrolllerSubreddit {
	Scrolller
}

fn (mut x ScrolllerSubreddit) items() ! {
	post_items(mut x)!
}

fn (mut x ScrolllerSubreddit) posts(emit Emit) ! {
	url, query := x.group(0), x.group(1)
	mut filter := value.none_
	sort := 'RANDOM'

	if query != '' {
		params := text.parse_query(query)
		if params.has('filter') {
			filter = v(text.upper(params.get('filter').str()).trim_right('S'))
		}
	}

	subreddit := x.request_graphql('SubredditQuery', value.dict({
		'url':    v(url)
		'filter': filter
		'sortBy': v(sort)
		'limit':  v(50)
	}), true)!.at('getSubreddit')!

	variables := value.dict({
		'subredditId': subreddit.at('id')!
		'iterator':    value.none_
		'filter':      filter
		'sortBy':      v(sort)
		'limit':       v(50)
		'isNsfw':      subreddit.at('isNsfw')!
	})
	x.pagination('SubredditChildrenQuery', variables, subreddit.at('children')!, emit)!
}

// ScrolllerUser is for media from a scrolller Reddit user.
struct ScrolllerUser {
	Scrolller
}

fn (mut x ScrolllerUser) items() ! {
	post_items(mut x)!
}

fn (mut x ScrolllerUser) posts(emit Emit) ! {
	query := 'UserPostsQuery'
	variables := value.dict({
		'username': v(text.unquote(x.group(0)))
		'iterator': value.none_
		'limit':    v(40)
		'filter':   value.none_
		'sortBy':   v('RANDOM')
		'isNsfw':   v(true)
	})

	mut posts := x.request_graphql(query, variables, true)!.at('getUserPosts')!
	if !posts.is_dict() {
		return value.new_error('AttributeError', "'${posts.type_name()}' object has no attribute 'get'")
	}
	if !posts.get('items').truthy() {
		posts = value.none_
		variables.set('isNsfw', false)
	}

	x.pagination(query, variables, posts, emit)!
}

// ScrolllerFollowing is for followed scrolller subreddits.
struct ScrolllerFollowing {
	Scrolller
}

fn (mut x ScrolllerFollowing) items() ! {
	x.login()!

	if !x.auth_token.truthy() {
		return exception.authorization('Login required')
	}

	variables := value.dict({
		'iterator': value.none_
		'filter':   value.none_
		'limit':    v(10)
		'isNsfw':   v(false)
		'sortBy':   v('RANDOM')
	})

	x.pagination('GetFollowingSubreddits', variables, value.none_, fn [mut x] (subreddit Value) ! {
		url := x.root + subreddit.at('url')!.to_str()!
		subreddit.set('_extractor', 'ScrolllerSubredditExtractor')
		x.yield_queue(url, subreddit)!
	})!
}

// ScrolllerPost is for media from a single scrolller post.
struct ScrolllerPost {
	Scrolller
}

fn (mut x ScrolllerPost) items() ! {
	post_items(mut x)!
}

fn (mut x ScrolllerPost) posts(emit Emit) ! {
	variables := v({
		'url': '/' + x.group(0)
	})
	data := x.request_graphql('SubredditPostQuery', variables, true)!
	emit(data.at('getPost')!)!
}
