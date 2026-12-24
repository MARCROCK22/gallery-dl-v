// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cum.st/
module onlyhaven

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?cum\.st'

// site is what the classes have in common.
const site = Class{
	category:       'onlyhaven'
	directory_fmt:  ['{category}', '{service}', '{user}']
	filename_fmt:   '{id}_{title!W:X64/.../}_{num:>02}_{filename[:180]}.{extension}'
	archive_fmt:    '{service}_{user}_{id}_{num}'
	root:           'https://cum.st'
	cookies_domain: '.cum.st'
}

pub const classes = [
	Class{
		...site
		name:           'OnlyhavenUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + r'/creators/([^/?#]+)/([^/?#]+)/?(?:\?(?!tab=)([^#]+))?(?:$|#)'
		example:        'https://cum.st/creators/SERVICE/12345'
		new:            fn () Site {
			return &User{}
		}
	},
	Class{
		...site
		name:        'OnlyhavenUserPostsExtractor'
		subcategory: 'user-posts'
		pattern:     base_pattern + r'/creators/([^/?#]+)/([^/?#]+)/?\?tab=posts(?:&([^#]+))?'
		example:     'https://cum.st/creators/SERVICE/12345?tab=posts'
		new:         fn () Site {
			return &UserPosts{}
		}
	},
	Class{
		...site
		name:        'OnlyhavenUserDmsExtractor'
		subcategory: 'user-dms'
		pattern:     base_pattern + r'/creators/([^/?#]+)/([^/?#]+)/?\?tab=dms(?:&([^#]+))?'
		example:     'https://cum.st/creators/SERVICE/12345?tab=dms'
		new:         fn () Site {
			return &UserDms{}
		}
	},
	Class{
		...site
		name:        'OnlyhavenPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/creators/([^/?#]+)/([^/?#]+)/post/([^/?#]+)'
		example:     'https://cum.st/creators/SERVICE/12345/post/12345'
		new:         fn () Site {
			return &Post{}
		}
	},
	Class{
		...site
		name:        'OnlyhavenDmExtractor'
		subcategory: 'dm'
		pattern:     base_pattern + '/creators/([^/?#]+)/([^/?#]+)/dm/([^/?#]+)'
		example:     'https://cum.st/creators/SERVICE/12345/dm/12345'
		new:         fn () Site {
			return &Dm{}
		}
	},
	Class{
		...site
		name:        'OnlyhavenPostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + r'/(posts)(?:/?\?([^#]+))?'
		example:     'https://cum.st/posts'
		new:         fn () Site {
			return &Posts{}
		}
	},
]

// Onlyhaven is the base of the onlyhaven extractors.
struct Onlyhaven {
	extractor.Extractor
mut:
	root_dl    string = 'https://cdn.cum.st/media'
	creator_id Value
	api        &OnlyhavenAPI = unsafe { nil }
}

// PostsSite is a site whose items() is post_items().
interface PostsSite {
	Site
mut:
	onlyhaven() &Onlyhaven
	// posts emits the post objects.
	posts(emit Emit) !
}

fn (mut x Onlyhaven) onlyhaven() &Onlyhaven {
	return unsafe { &x }
}

fn (mut x Onlyhaven) setup() ! {
	x.set_category(x.cls.category, x.group(0))
}

fn (mut x Onlyhaven) init() ! {
	domain := x.config('domain')
	if domain.truthy() {
		x.root = if domain.str() == 'auto' {
			text.root_from_url(x.url)
		} else {
			text.ensure_http_scheme(domain.str())
		}
		lhs, sep, rhs := text.partition(x.root, '://')
		x.root_dl = '${lhs}${sep}e1.${rhs}/media'
		x.cookies_domain = '.' + rhs
	}

	x.api = &OnlyhavenAPI{
		extractor: x.onlyhaven()
		root:      x.root + '/api'
	}
}

// post_items is OnlyhavenExtractor.items().
fn post_items(mut s PostsSite) ! {
	mut x := s.onlyhaven()
	metadata := x.config('metadata', v(true)).truthy()
	creator_info := new_dict()

	// prevent files from being sent with gzip compression
	headers := v({
		'Accept-Encoding': 'identity'
	})

	s.posts(fn [mut x, metadata, creator_info, headers] (post Value) ! {
		post.set('_http_headers', headers)
		service := post.at('service')!.str()
		creator_id := post.get('creatorId').or_(x.creator_id)
		post.set('user', creator_id)
		ts := post.get('published').or_(post.get('added'))
		post.set('date', if ts.truthy() { dt.parse_ts(ts) } else { dt.none_ })
		chtml := post.get('captionHtml')
		if chtml.truthy() {
			post.set('title', text.unescape(text.remove_html(chtml.str())))
		} else {
			post.set('title', post.get('caption').or_(post.get('captionText')).or_(v('')))
		}

		if metadata {
			key := '${service}_${creator_id}'
			if !creator_info.has(key) {
				creator_info.set(key, x.creator_profile(service, creator_id, post)!)
			}
			creator := creator_info.at(key)!
			post.set('user_profile', creator)
			post.set('username', creator.at('name')!)
		}

		mut files := []Value{}
		for file in post.at('attachments')!.iter()! {
			variant := largest(file) or {
				if value.error_name(err) != 'KeyError' {
					return err
				}
				if file.get('locked').truthy() {
					x.log.warning("${post.at('id')!}/${file.get('position')}: 'Locked' file")
				} else {
					x.log.warning('${post.at('id')!}/${file.get('position')}: General error (${value.error_name(err)}: ${err.msg()})')
				}
				continue
			}
			path := variant.at('name')!.str()
			file.set('url', '${x.root_dl}/${file.at('storageKey')!}/${path}')

			name := file.get('originalFilename')
			if name.truthy() {
				text.nameext_from_name(name.str(), file)
				if !file.at('extension')!.truthy() {
					file.set('extension', text.ext_from_url(path))
				}
			} else {
				text.nameext_from_url(path, file)
			}

			files << file
		}

		post.set('count', files.len)
		x.yield_directory(post)!
		for i, file in files {
			post.set('num', i + 1)
			file.set('file_id', file.pop('id'))
			post.update(file)
			x.yield_url(file.at('url')!.str(), post)!
		}
	})!
}

// creator_profile is the profile of the creator of a post, with a list of tags.
fn (mut x Onlyhaven) creator_profile(service string, creator_id Value, post Value) !Value {
	creator := x.api.creator_profile(service, creator_id) or {
		if !exception.is_a(err, .http) {
			return err
		}
		x.log.warning("${service}/${creator_id}/${post.at('id')!}: 'Creator not found'")
		// upstream ends with a TypeError here, as it cannot set the tags of util.NONE
		return util.none_
	}
	mut tags := []Value{}
	if creator.has('communityTags') {
		for tag in creator.pop('communityTags').iter()! {
			tags << tag.at('label')!
		}
	}
	creator.set('tags', tags)
	return creator
}

// largest is the variant of a file that has the most bytes.
fn largest(file Value) !Value {
	variants := file.at('variants')!.iter()!
	if variants.len == 0 {
		return value.new_error('ValueError', 'max() arg is an empty sequence')
	}
	mut best := variants[0]
	for variant in variants[1..] {
		if variant.get_or('bytes', 0).compare(best.get_or('bytes', 0))! > 0 {
			best = variant
		}
	}
	return best
}

// expand emits the complete objects of the posts that `posts` emits.
fn (mut x Onlyhaven) expand(posts fn (Emit) !, creator_post fn (string, Value, string) !Value, emit Emit) ! {
	creator_id := x.creator_id
	x.api.compact = true
	posts(fn [creator_id, creator_post, emit] (post Value) ! {
		cid := post.get('creatorId').or_(creator_id)
		expanded_post := creator_post(post.at('service')!.str(), cid, post.at('id')!.str())!
		expanded_post.set('creatorId', cid)
		emit(expanded_post)!
	})!
}

fn offset_of(params Value, key string) i64 {
	pnum := params.get(key)
	if pnum.truthy() {
		return 50 * (text.parse_int(pnum, 1) - 1)
	}
	return text.parse_int(params.get('o'))
}

// User is for an onlyhaven creator
struct User {
	Onlyhaven
}

fn (mut x User) items() ! {
	base := '${x.root}/creators/${x.group(0)}/${x.group(1)}?tab='
	posts := if !x.has_group(2) { base + 'posts' } else { '${base}posts&${x.group(2)}' }
	x.dispatch_extractors([
		['OnlyhavenUserPostsExtractor', posts],
		['OnlyhavenUserDmsExtractor', base + 'dms'],
	],
		default: ['user-posts']
		alt:     [['user-posts', 'posts', ''], ['user-dms', 'dms', '']]
	)!
}

// UserPosts is for all posts from an onlyhaven user listing
struct UserPosts {
	Onlyhaven
}

fn (mut x UserPosts) items() ! {
	post_items(mut x)!
}

fn (mut x UserPosts) posts(emit Emit) ! {
	x.kwdict.set('source', 'post')
	service := x.group(0)
	x.creator_id = v(x.group(1))
	params := text.parse_query(x.group(2))

	posts := fn [mut x, service, params] (emit Emit) ! {
		x.api.creator_posts(service, x.creator_id, offset_of(params, 'pppage'), params.get('ppq'),
			params.get('pptype'), params.get('ppsort'), emit)!
	}
	if x.config('expand').truthy() {
		x.expand(posts, fn [mut x] (service string, creator_id Value, post_id string) !Value {
			return x.api.creator_post(service, creator_id, post_id)!
		}, emit)!
	} else {
		posts(emit)!
	}
}

// UserDms is for all DMs from an onlyhaven user listing
struct UserDms {
	Onlyhaven
}

fn (mut x UserDms) items() ! {
	post_items(mut x)!
}

fn (mut x UserDms) posts(emit Emit) ! {
	x.kwdict.set('source', 'dm')
	service := x.group(0)
	x.creator_id = v(x.group(1))
	params := text.parse_query(x.group(2))

	posts := fn [mut x, service, params] (emit Emit) ! {
		x.api.creator_dms(service, x.creator_id, offset_of(params, 'mpage'), params.get('mq'),
			params.get('mtype'), params.get('msort'), emit)!
	}
	if x.config('expand').truthy() {
		x.expand(posts, fn [mut x] (service string, creator_id Value, dm_id string) !Value {
			return x.api.creator_dm(service, creator_id, dm_id)!
		}, emit)!
	} else {
		posts(emit)!
	}
}

// Post is for a single onlyhaven post
struct Post {
	Onlyhaven
}

fn (mut x Post) items() ! {
	post_items(mut x)!
}

fn (mut x Post) posts(emit Emit) ! {
	x.kwdict.set('source', 'post')
	x.creator_id = v(x.group(1))
	emit(x.api.creator_post(x.group(0), x.creator_id, x.group(2))!)!
}

// Dm is for a single onlyhaven DM
struct Dm {
	Onlyhaven
}

fn (mut x Dm) items() ! {
	post_items(mut x)!
}

fn (mut x Dm) posts(emit Emit) ! {
	x.kwdict.set('source', 'dm')
	x.creator_id = v(x.group(1))
	emit(x.api.creator_dm(x.group(0), x.creator_id, x.group(2))!)!
}

// Posts is for onlyhaven post listings
struct Posts {
	Onlyhaven
}

fn (mut x Posts) items() ! {
	post_items(mut x)!
}

fn (mut x Posts) posts(emit Emit) ! {
	x.kwdict.set('source', 'post')
	x.creator_id = v(0)
	params := text.parse_query(x.group(1))

	posts := fn [mut x, params] (emit Emit) ! {
		x.api.posts(offset_of(params, 'ppage'), params.get('pq'), params.get('pservice'),
			params.get('ptype'), params.get('psort'), emit)!
	}
	if x.config('expand').truthy() {
		x.expand(posts, fn [mut x] (service string, creator_id Value, post_id string) !Value {
			return x.api.creator_post(service, creator_id, post_id)!
		}, emit)!
	} else {
		posts(emit)!
	}
}

// OnlyhavenAPI is the interface for the OnlyHaven API
//
// https://cum.st/swagger/index.html
@[heap]
struct OnlyhavenAPI {
	root string
mut:
	extractor &Onlyhaven
	compact   bool
}

fn (mut a OnlyhavenAPI) account_favorites(typ string) !Value {
	endpoint := '/v1/account/favorites'
	params := value.dict({
		'type': v(typ)
	})
	return a.call(endpoint, params)!
}

fn (mut a OnlyhavenAPI) creators() !Value {
	endpoint := '/v1/creators'
	return a.call(endpoint, value.none_)!
}

fn (mut a OnlyhavenAPI) creator_posts(service string, creator_id Value, offset i64, query Value, typ Value, sort Value, emit Emit) ! {
	endpoint := '/v1/${service}/user/${creator_id}/posts'
	params := value.dict({
		'o':    v(offset)
		'q':    query
		'type': typ
		'sort': sort
	})
	a.pagination(endpoint, params, 50, 'posts', emit)!
}

fn (mut a OnlyhavenAPI) creator_dms(service string, creator_id Value, offset i64, query Value, typ Value, sort Value, emit Emit) ! {
	endpoint := '/v1/${service}/user/${creator_id}/dms'
	params := value.dict({
		'o':    v(offset)
		'q':    query
		'type': typ
		'sort': sort
	})
	a.pagination(endpoint, params, 50, 'dms', emit)!
}

fn (mut a OnlyhavenAPI) creator_post(service string, creator_id Value, post_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/post/${post_id}'
	return a.call(endpoint, value.none_)!
}

fn (mut a OnlyhavenAPI) creator_dm(service string, creator_id Value, dm_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/dm/${dm_id}'
	return a.call(endpoint, value.none_)!
}

fn (mut a OnlyhavenAPI) creator_profile(service string, creator_id Value) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/profile'
	return a.call(endpoint, value.none_)!
}

fn (mut a OnlyhavenAPI) creator_links(service string, creator_id Value) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/links'
	return a.call(endpoint, value.none_)!
}

fn (mut a OnlyhavenAPI) posts(offset i64, query Value, service Value, typ Value, sort Value, emit Emit) ! {
	endpoint := '/v1/posts'
	params := value.dict({
		'o':       v(offset)
		'q':       query
		'service': service
		'type':    typ
		'sort':    sort
	})
	a.pagination(endpoint, params, 50, 'posts', emit)!
}

fn (mut a OnlyhavenAPI) call(endpoint string, params Value) !Value {
	return a.extractor.request_json(a.root + endpoint, params: params, encoding: 'utf-8')!
}

fn (mut a OnlyhavenAPI) pagination(endpoint string, params Value, batch int, key string, emit Emit) ! {
	mut offset := text.parse_int(params.get('o'))
	offset -= ((offset % batch) + batch) % batch
	params.set('o', offset)
	params.set('n', batch)
	params.set('compact', if a.compact { '1' } else { '0' })

	for {
		data := a.call(endpoint, params)!

		total := data.get('total')
		items := data.get(key)
		if !items.truthy() {
			break
		}
		for item in items.iter()! {
			emit(item)!
		}

		offset += batch
		params.set('o', offset)
		if total.truthy() && total.compare(v(offset))! < 0 {
			break
		}
	}
}
