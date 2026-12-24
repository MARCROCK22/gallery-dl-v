// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://e621.net/ and other e621 instances
module e621

import gallery_dl.dt
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.extractor.danbooru { DanbooruExtractor }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, collect, dict, new_dict, v }

const family = extractor.new_family('E621', [
	Instance{
		category: 'e621'
		root:     'https://e621.net'
		pattern:  r'e621\.(?:net|cc)'
	},
	Instance{
		category: 'e926'
		root:     'https://e926.net'
		pattern:  r'e926\.net'
	},
	Instance{
		category: 'blep'
		root:     'https://blep.art'
		pattern:  r'blep\.art'
	},
	Instance{
		category: 'hmofa'
		root:     'https://hmofa.gallery'
		pattern:  r'hmofa\.gallery'
	},
	Instance{
		category: 'floofgens'
		root:     'https://floofgens.net'
		pattern:  r'floofgens\.net'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:         'E621'
	filename_fmt:         '{category}_{id}_{filename}.{extension}'
	useragent:            util.useragent_gallerydl + ' (by mikf)'
	request_interval:     '0.5-1.5'
	request_interval_min: 1.0
	family:               family
}

pub const classes = [
	Class{
		...site
		name:          'E621TagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'/posts?(?:\?[^#]*?tags=|/index/\d+/)([^&#]*)'
		example:       'https://e621.net/posts?tags=TAG'
		new:           fn () Site {
			return &E621Tag{}
		}
	},
	Class{
		...site
		name:          'E621PoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool[id]} {pool[name]}']
		filename_fmt:  '{num:>04}_{id}_{filename}.{extension}'
		archive_fmt:   'p_{pool[id]}_{id}'
		pattern:       r'/pool(?:s|/show)/(\d+)'
		example:       'https://e621.net/pools/12345'
		new:           fn () Site {
			return &E621Pool{}
		}
	},
	Class{
		...site
		name:        'E621PostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     r'/p(?:ost(?:s|/show)/(\d+)|/(\w+))'
		example:     'https://e621.net/posts/12345'
		new:         fn () Site {
			return &E621Post{}
		}
	},
	Class{
		...site
		name:          'E621PopularExtractor'
		subcategory:   'popular'
		directory_fmt: ['{category}', 'popular', '{scale}', '{date}']
		archive_fmt:   'P_{scale[0]}_{date}_{id}'
		pattern:       r'/(?:explore/posts/)?popular(?:\?([^#]*))?'
		example:       'https://e621.net/explore/posts/popular'
		new:           fn () Site {
			return &E621Popular{}
		}
	},
	Class{
		...site
		name:        'E621ArtistExtractor'
		subcategory: 'artist'
		pattern:     r'/artists/(\d+)'
		example:     'https://e621.net/artists/12345'
		new:         fn () Site {
			return &E621Artist{}
		}
	},
	Class{
		...site
		name:        'E621ArtistSearchExtractor'
		subcategory: 'artist-search'
		pattern:     r'/artists/?\?([^#]+)'
		example:     'https://e621.net/artists?QUERY'
		new:         fn () Site {
			return &E621ArtistSearch{}
		}
	},
	Class{
		...site
		name:          'E621FavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'Favorites', '{user_id}']
		archive_fmt:   'f_{user_id}_{id}'
		pattern:       r'/favorites(?:\?([^#]*))?'
		example:       'https://e621.net/favorites'
		new:           fn () Site {
			return &E621Favorite{}
		}
	},
	Class{
		name:         'E621FrontendExtractor'
		category:     'e621'
		subcategory:  'frontend'
		basecategory: 'E621'
		pattern:      r'(?:https?://)?e621\.(?:cc/\?tags|anthro\.fr/\?q)=([^&#]*)'
		example:      'https://e621.cc/?tags=TAG'
		new:          fn () Site {
			return &E621Frontend{}
		}
	},
]

// The functions here are the methods of E621Extractor. The structs embed those of danbooru.

fn init_(mut x DanbooruExtractor) ! {
	x.page_limit = 750
	x.per_page = 320
	x.init()!
}

fn items(mut s danbooru.DanbooruSite, mut x DanbooruExtractor) ! {
	option := x.config('metadata')
	includes := if !option.truthy() {
		[]string{}
	} else if option.is_str() {
		option.s.split(',')
	} else if option.is_list() {
		option.strings()
	} else {
		['notes', 'pools', 'comments', 'verified']
	}

	notes := 'notes' in includes
	pools := 'pools' in includes
	comments := 'comments' in includes
	if 'verified' in includes {
		x.get_verified = fn [mut x] (ids string) !Value {
			return verified_posts(mut x, ids)!
		}
	}

	mut tags_categories := false
	if x.config('v1').truthy() {
		// request API responses in the old 'v1' layout
		x.params_extra = dict({
			'v1': v('true')
		})
	} else if x.config('tags', v(true)).truthy() {
		// request tags grouped by category
		x.params_extra = dict({
			'mode': v('extended')
		})
		tags_categories = true
	}

	data := s.metadata()!
	s.posts(fn [mut x, notes, pools, comments, tags_categories, data] (post Value) ! {
		if post.has('files') {
			transform_post_v2(post)!
		}
		file := post.at('file')!

		if !file.at('url')!.truthy() {
			md5 := file.at('md5')!
			if !md5.is_str() {
				return value.new_error('TypeError', "'${md5.type_name()}' object is not subscriptable")
			}
			file.set('url', 'https://static1.${value.slice(x.root, 8)}/data/${value.slice(md5.s, 0, 2)}/${value.slice(md5.s, 2, 4)}/${md5}.${file.at('ext')!}')
		}

		if notes && post.get('has_notes').truthy() {
			post.set('notes', get_notes(mut x, post.at('id')!)!)
		}

		if pools {
			post_pools := post.at('pools')!
			if post_pools.truthy() {
				ids := post_pools.iter()!.map(it.str()).join(',')
				post.set('pools', x.cache('e621._get_pools-${ids}', fn [mut x, ids] () !Value {
					return get_pools(mut x, ids)!
				})!)
			}
		}

		if comments && post.at('comment_count')!.truthy() {
			post.set('comments', get_comments(mut x, post.at('id')!)!)
		}

		post.set('filename', file.at('md5')!)
		post.set('extension', file.at('ext')!)
		post.set('date', dt.parse_iso(post.at('created_at')!))

		categories := post.at('tags')!
		if categories.is_dict() {
			mut tags := []string{}
			for category, tags_cat in categories.items() {
				if tags_categories {
					post.set('tags_' + category, tags_cat)
				}
				tags << tags_cat.iter()!.map(it.str())
			}
			tags.sort()
			post.set('tags', tags)
		}

		post.update(data)
		x.yield_directory(post)!
		x.yield_url(file.at('url')!.str(), post)!
	})!
}

fn import_blacklist_(mut x DanbooruExtractor) !Value {
	x.log.info('Importing account blacklist')
	username, _ := x.get_auth_info()!
	name := if username != '' { username } else { x.config('username').str() }
	url := '${x.root}/users/${name}.json'
	user := x.request_json(url)!
	return v(text.splitlines(user.at('blacklisted_tags')!.as_str('splitlines')!))
}

// transform_post_v2 converts a post from the 'v2' API layout to the previous one.
fn transform_post_v2(post Value) ! {
	files := post.pop('files')
	has := post.at('has')!
	post.delete('has')
	meta := files.at('meta')!

	file := dict({
		'md5':  meta.at('md5')!
		'ext':  meta.at('ext')!
		'size': meta.at('size')!
	}).merge(files.at('original')!)
	post.set('file', file)

	preview := files.at('preview')!
	post.set('preview', dict({
		'url':    preview.at('jpg')!
		'alt':    preview.at('webp')!
		'width':  preview.at('width')!
		'height': preview.at('height')!
	}))

	if has.get('sample').truthy() {
		sample := files.at('sample')!
		post.set('sample', dict({
			'url':        sample.at('jpg')!
			'alt':        sample.at('webp')!
			'width':      sample.at('width')!
			'height':     sample.at('height')!
			'alternates': files.get('video').or_(new_dict())
			'has':        v(true)
		}))
	} else {
		post.set('sample', dict({
			'url':        value.none_
			'alt':        value.none_
			'width':      file.at('width')!
			'height':     file.at('height')!
			'alternates': new_dict()
			'has':        v(false)
		}))
	}

	stats := post.at('stats')!
	post.delete('stats')
	for key in ['score', 'fav_count', 'comment_count', 'is_favorited', 'vote'] {
		post.set(key, stats.at(key)!)
	}

	post.set('has_notes', has.get('notes'))
	post.set('duration', meta.get('duration'))

	relationships := post.at('relationships')!
	relationships.set('has_children', has.get('children'))
	relationships.set('has_active_children', has.get('active_children'))
}

fn get_notes(mut x DanbooruExtractor, id Value) !Value {
	return x.request_json('${x.root}/notes.json?search[post_id]=${id}')!
}

fn get_comments(mut x DanbooruExtractor, id Value) !Value {
	// https://e621.net/forum_topics/38448
	return x.request_json('${x.root}/comments.json?group_by=comment&search[post_id]=${id}')!
}

fn get_pools(mut x DanbooruExtractor, ids string) !Value {
	pools := x.request_json('${x.root}/pools.json?search[id]=${ids}')!
	for pool in pools.iter()! {
		pool.set('name', pool.at('name')!.as_str('replace')!.replace('_', ' '))
	}
	return pools
}

// verified_posts is _get_verified(): the set of those IDs whose posts are verified.
fn verified_posts(mut x DanbooruExtractor, ids string) !Value {
	url := x.root + '/posts.json'
	params := dict({
		'only': v('id')
		'tags': v('id:${ids} artverified:true')
	})
	mut verified := []Value{}
	for meta in x.request_json(url, params: params)!.iter()! {
		verified << meta.at('id')!
	}
	return value.new_set(verified)!
}

// E621Tag extracts e621 posts from tag searches.
struct E621Tag {
	danbooru.DanbooruTag
}

fn (mut x E621Tag) init() ! {
	init_(mut x.DanbooruExtractor)!
}

fn (mut x E621Tag) items() ! {
	items(mut x, mut x.DanbooruExtractor)!
}

fn (mut x E621Tag) import_blacklist() !Value {
	return import_blacklist_(mut x.DanbooruExtractor)!
}

// E621Pool extracts e621 pools.
struct E621Pool {
	danbooru.DanbooruPool
}

fn (mut x E621Pool) init() ! {
	init_(mut x.DanbooruExtractor)!
}

fn (mut x E621Pool) items() ! {
	items(mut x, mut x.DanbooruExtractor)!
}

fn (mut x E621Pool) import_blacklist() !Value {
	return import_blacklist_(mut x.DanbooruExtractor)!
}

fn (mut x E621Pool) posts(emit Emit) ! {
	x.log.info('Collecting posts of pool ${x.pool_id}')

	params := dict({
		'tags': v('pool:' + x.pool_id)
	})
	mut id_to_post := map[string]Value{}
	for post in collect(fn [mut x, params] (emit Emit) ! {
		x.pagination('/posts.json', params, '', emit)!
	})! {
		id_to_post[post.at('id')!.hash_key()!] = post
	}

	mut posts := []Value{}
	for i, pid in x.post_ids.iter()! {
		if post := id_to_post[pid.hash_key()!] {
			post.set('num', i + 1)
			posts << post
		} else {
			x.log.warning('Post ${pid} is unavailable')
		}
	}
	for post in posts {
		emit(post)!
	}
}

// E621Post extracts single e621 posts.
struct E621Post {
	DanbooruExtractor
}

fn (mut x E621Post) init() ! {
	init_(mut x.DanbooruExtractor)!
}

fn (mut x E621Post) items() ! {
	items(mut x, mut x.DanbooruExtractor)!
}

fn (mut x E621Post) import_blacklist() !Value {
	return import_blacklist_(mut x.DanbooruExtractor)!
}

fn (mut x E621Post) posts(emit Emit) ! {
	pid := if x.group(-2) != '' {
		x.group(-2)
	} else {
		id := value.parse_int(x.group(-1), 32) or {
			return value.new_error('ValueError', 'invalid literal for int() with base 32: ${value.str_repr(x.group(-1))}')
		}
		id.str()
	}
	url := '${x.root}/posts/${pid}.json'
	mut post := x.request_json(url, params: x.params_extra)!
	if post.has('post') {
		post = post.at('post')!
	}
	if get_verified := x.get_verified {
		post.set('verified', get_verified(pid)!.contains(post.at('id')!))
	}
	emit(post)!
}

// E621Popular extracts popular images from e621.
struct E621Popular {
	danbooru.DanbooruPopular
}

fn (mut x E621Popular) init() ! {
	init_(mut x.DanbooruExtractor)!
}

fn (mut x E621Popular) items() ! {
	items(mut x, mut x.DanbooruExtractor)!
}

fn (mut x E621Popular) import_blacklist() !Value {
	return import_blacklist_(mut x.DanbooruExtractor)!
}

fn (mut x E621Popular) posts(emit Emit) ! {
	x.pagination('/popular.json', x.params, '', emit)!
}

// E621Artist extracts e621 artists.
struct E621Artist {
	danbooru.DanbooruArtist
}

fn (mut x E621Artist) init() ! {
	init_(mut x.DanbooruExtractor)!
}

fn (mut x E621Artist) items() ! {
	danbooru.items_artists(mut x, 'E621TagExtractor')!
}

fn (mut x E621Artist) import_blacklist() !Value {
	return import_blacklist_(mut x.DanbooruExtractor)!
}

// E621ArtistSearch extracts e621 artist searches.
struct E621ArtistSearch {
	danbooru.DanbooruArtistSearch
}

fn (mut x E621ArtistSearch) init() ! {
	init_(mut x.DanbooruExtractor)!
}

fn (mut x E621ArtistSearch) items() ! {
	danbooru.items_artists(mut x, 'E621TagExtractor')!
}

fn (mut x E621ArtistSearch) import_blacklist() !Value {
	return import_blacklist_(mut x.DanbooruExtractor)!
}

// E621Favorite extracts e621 favorites.
struct E621Favorite {
	DanbooruExtractor
mut:
	query Value
}

fn (mut x E621Favorite) init() ! {
	init_(mut x.DanbooruExtractor)!
}

fn (mut x E621Favorite) items() ! {
	items(mut x, mut x.DanbooruExtractor)!
}

fn (mut x E621Favorite) import_blacklist() !Value {
	return import_blacklist_(mut x.DanbooruExtractor)!
}

fn (mut x E621Favorite) metadata() !Value {
	x.query = text.parse_query(x.group(-1))
	return dict({
		'user_id': x.query.get_or('user_id', '')
	})
}

fn (mut x E621Favorite) posts(emit Emit) ! {
	x.pagination('/favorites.json', x.query, '', emit)!
}

// E621Frontend extracts alternative e621 frontends.
struct E621Frontend {
	extractor.Extractor
}

fn (mut x E621Frontend) setup() ! {
	// its initialize() does nothing, like the one of Dispatch
	x.dispatch = true
}

fn (mut x E621Frontend) items() ! {
	url := 'https://e621.net/posts?tags=' + x.group(0)
	data := dict({
		'_extractor': v('E621TagExtractor')
	})
	x.yield_queue(url, data)!
}
