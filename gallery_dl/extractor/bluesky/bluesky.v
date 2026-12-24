// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://bsky.app/
module bluesky

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:(?:www\.)?(?:c|[fv]x)?bs[ky]y[ex]?\.app|main\.bsky\.dev)'

// site is what the classes have in common.
const site = Class{
	category:      'bluesky'
	directory_fmt: ['{category}', '{author[handle]}']
	filename_fmt:  '{createdAt[:19]}_{post_id}_{num}.{extension}'
	archive_fmt:   '{filename}'
	root:          'https://bsky.app'
}

pub const classes = [
	Class{
		...site
		name:        'BlueskyUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + '/profile/([^/?#]+)\$'
		example:     'https://bsky.app/profile/HANDLE'
		new:         fn () Site {
			return &BlueskyUser{}
		}
	},
	Class{
		...site
		name:        'BlueskyPostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + '/profile/([^/?#]+)/posts'
		example:     'https://bsky.app/profile/HANDLE/posts'
		new:         fn () Site {
			return &BlueskyAuthorFeed{
				filter: 'posts_and_author_threads'
			}
		}
	},
	Class{
		...site
		name:        'BlueskyRepliesExtractor'
		subcategory: 'replies'
		pattern:     base_pattern + '/profile/([^/?#]+)/replies'
		example:     'https://bsky.app/profile/HANDLE/replies'
		new:         fn () Site {
			return &BlueskyAuthorFeed{
				filter: 'posts_with_replies'
			}
		}
	},
	Class{
		...site
		name:        'BlueskyMediaExtractor'
		subcategory: 'media'
		pattern:     base_pattern + '/profile/([^/?#]+)/media'
		example:     'https://bsky.app/profile/HANDLE/media'
		new:         fn () Site {
			return &BlueskyAuthorFeed{
				filter: 'posts_with_media'
			}
		}
	},
	Class{
		...site
		name:        'BlueskyVideoExtractor'
		subcategory: 'video'
		pattern:     base_pattern + '/profile/([^/?#]+)/video'
		example:     'https://bsky.app/profile/HANDLE/video'
		new:         fn () Site {
			return &BlueskyAuthorFeed{
				filter: 'posts_with_video'
			}
		}
	},
	Class{
		...site
		name:        'BlueskyLikesExtractor'
		subcategory: 'likes'
		pattern:     base_pattern + '/profile/([^/?#]+)/likes'
		example:     'https://bsky.app/profile/HANDLE/likes'
		new:         fn () Site {
			return &BlueskyLikes{}
		}
	},
	Class{
		...site
		name:        'BlueskyFeedExtractor'
		subcategory: 'feed'
		pattern:     base_pattern + '/profile/([^/?#]+)/feed/([^/?#]+)'
		example:     'https://bsky.app/profile/HANDLE/feed/NAME'
		new:         fn () Site {
			return &BlueskyFeed{}
		}
	},
	Class{
		...site
		name:        'BlueskyListExtractor'
		subcategory: 'list'
		pattern:     base_pattern + '/profile/([^/?#]+)/lists/([^/?#]+)'
		example:     'https://bsky.app/profile/HANDLE/lists/ID'
		new:         fn () Site {
			return &BlueskyList{}
		}
	},
	Class{
		...site
		name:        'BlueskyFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/profile/([^/?#]+)/follows'
		example:     'https://bsky.app/profile/HANDLE/follows'
		new:         fn () Site {
			return &BlueskyFollowing{}
		}
	},
	Class{
		...site
		name:        'BlueskyPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/profile/([^/?#]+)/post/([^/?#]+)'
		example:     'https://bsky.app/profile/HANDLE/post/ID'
		new:         fn () Site {
			return &BlueskyPost{}
		}
	},
	Class{
		...site
		name:        'BlueskyInfoExtractor'
		subcategory: 'info'
		pattern:     base_pattern + '/profile/([^/?#]+)/info'
		example:     'https://bsky.app/profile/HANDLE/info'
		new:         fn () Site {
			return &BlueskyInfo{}
		}
	},
	Class{
		...site
		name:         'BlueskyAvatarExtractor'
		subcategory:  'avatar'
		filename_fmt: 'avatar_{post_id}.{extension}'
		pattern:      base_pattern + '/profile/([^/?#]+)/avatar'
		example:      'https://bsky.app/profile/HANDLE/avatar'
		new:          fn () Site {
			return &BlueskyImage{
				image: 'avatar'
			}
		}
	},
	Class{
		...site
		name:         'BlueskyBackgroundExtractor'
		subcategory:  'background'
		filename_fmt: 'background_{post_id}.{extension}'
		pattern:      base_pattern + '/profile/([^/?#]+)/ba(?:nner|ckground)'
		example:      'https://bsky.app/profile/HANDLE/banner'
		new:          fn () Site {
			return &BlueskyImage{
				image: 'banner'
			}
		}
	},
	Class{
		...site
		name:        'BlueskySearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search(?:/|\?q=)(.+)'
		example:     'https://bsky.app/search?q=QUERY'
		new:         fn () Site {
			return &BlueskySearch{}
		}
	},
	Class{
		...site
		name:        'BlueskyHashtagExtractor'
		subcategory: 'hashtag'
		pattern:     base_pattern + '/hashtag/([^/?#]+)(?:/(top|latest))?'
		example:     'https://bsky.app/hashtag/NAME'
		new:         fn () Site {
			return &BlueskyHashtag{}
		}
	},
	Class{
		...site
		name:        'BlueskyBookmarkExtractor'
		subcategory: 'bookmark'
		pattern:     base_pattern + '/saved'
		example:     'https://bsky.app/saved'
		new:         fn () Site {
			return &BlueskyBookmark{}
		}
	},
]

// Bluesky is the base of the bluesky extractors.
struct Bluesky {
	extractor.Extractor
mut:
	api             &BlueskyAPI = unsafe { nil }
	metadata_user   bool
	metadata_facets bool
	user            Value
	user_did        string
	instance        string
	videos          bool
	quoted          bool
}

// PostSite is a site whose items() is post_items().
interface PostSite {
	Site
mut:
	bluesky() &Bluesky
	// posts emits the posts, or dicts with a 'post' or 'item'.
	posts(emit Emit) !
}

fn (mut x Bluesky) bluesky() &Bluesky {
	return unsafe { &x }
}

fn (mut x Bluesky) init() ! {
	option := x.config('metadata')
	mut meta := []string{}
	if option.truthy() {
		meta = if option.is_str() {
			option.s.replace(' ', '').split(',')
		} else if option.is_list() {
			option.strings()
		} else {
			['user', 'facets']
		}
	}
	x.metadata_user = 'user' in meta
	x.metadata_facets = 'facets' in meta

	x.api = new_api(mut x)!
	x.instance = x.root.all_after('://')
	x.videos = x.config('videos', v(true)).truthy()
	x.quoted = x.config('quoted', v(false)).truthy()
}

// post_items is BlueskyExtractor.items().
fn post_items(mut s PostSite) ! {
	mut x := s.bluesky()
	s.posts(fn [mut x] (item Value) ! {
		mut post := if item.has('post') {
			item.at('post')!
		} else if item.has('item') {
			item.at('item')!
		} else {
			item
		}
		if x.user_did != '' && post.at('author', 'did')! != v(x.user_did) {
			x.log.debug('Skipping ${post_id(post)!} (repost)')
			return
		}
		mut embed := post.get('embed')
		record := post.pop('record')
		if !record.is_dict() && !(record.is_list() && record.len() == 0) {
			x.log.debug("Skipping ${post_id(post)!} (no 'record')")
			return
		}
		post.update(record)

		for {
			x.prepare(post)!
			files := x.extract_files(post)!

			x.yield_directory(post)!
			if files.len > 0 {
				did := post.at('author', 'did')!.str()
				base := '${x.api.service(did)!}/xrpc/com.atproto.sync.getBlob?did=${did}&cid='
				for i, file in files {
					post.set('num', i + 1)
					post.update(file)
					x.yield_url(base + file.at('filename')!.str(), post)!
				}
			}

			if !x.quoted || !embed.truthy() || !embed.has('record') {
				break
			}

			mut quote := embed.at('record')!
			if quote.has('record') {
				quote = quote.at('record')!
			}
			val := quote.pop('value')
			if val.is_none() {
				break
			}
			quote.set('quote_id', post_id(post)!)
			quote.set('quote_by', post.at('author')!)
			embed = quote.get('embed')
			quote.update(val)
			post = quote
		}
	})!
}

fn (mut x Bluesky) posts_records(actor string, collection string, emit Emit) ! {
	depth := x.config('depth', v('0'))

	x.api.list_records(actor, collection, fn [mut x, depth, emit] (record Value) ! {
		uri := record.at('value', 'subject', 'uri') or {
			x.failed_record('record', err)
			return
		}
		if !uri.is_str() {
			x.failed_record(uri.or_(v('record')).str(), value.new_error('TypeError',
				"argument of type '${uri.type_name()}' is not iterable"))
			return
		}
		if uri.s.contains('/app.bsky.feed.post/') {
			posts := x.api.get_post_thread_uri(uri.s, depth) or {
				if !exception.is_a(err, .control) { // deleted post
					x.failed_record(uri.s, err)
				}
				return
			}
			for post in posts {
				emit(post)!
			}
		}
	})!
}

fn (mut x Bluesky) failed_record(uri string, err IError) {
	x.log.warning('Failed to extract ${uri} (${exception.name(err)}: ${err.msg()})')
}

// post_id is the last part of the URI of a post.
fn post_id(post Value) !string {
	return post.at('uri')!.str().all_after_last('/')
}

fn instance_of(handle string) string {
	parts := handle.split('.')
	return parts#[-2..].join('.')
}

fn (mut x Bluesky) prepare(post Value) ! {
	author := post.at('author')!
	author.set('instance', instance_of(author.at('handle')!.str()))

	if x.metadata_facets {
		tags := new_list()
		dids := new_list()
		uris := new_list()
		post.set('hashtags', tags)
		post.set('mentions', dids)
		post.set('uris', uris)
		if post.has('facets') {
			for facet in post.at('facets')!.iter()! {
				features := facet.at('features')!.idx(0)!
				if features.has('tag') {
					tags.push(features.at('tag')!)
				} else if features.has('did') {
					dids.push(features.at('did')!)
				} else if features.has('uri') {
					uris.push(features.at('uri')!)
				}
			}
		}
	}

	if x.metadata_user {
		post.set('user', x.user.or_(author))
	}

	post.set('instance', x.instance)
	post.set('post_id', post_id(post)!)
	post.set('date', dt.parse_iso(value.slice(post.at('createdAt')!.str(), 0, 19)))
}

fn (mut x Bluesky) extract_files(post Value) ![]Value {
	if !post.has('embed') {
		post.set('count', 0)
		return []
	}

	mut files := []Value{}
	mut media := post.at('embed')!
	if media.has('media') {
		media = media.at('media')!
	}

	if media.has('images') {
		for image in media.at('images')!.iter()! {
			files << extract_media(image, 'image') or { continue }
		}
	}
	if media.has('items') {
		for item in media.at('items')!.iter()! {
			files << extract_media(item, if item.has('image') { 'image' } else { 'video' }) or {
				continue
			}
		}
	}
	if media.has('video') && x.videos {
		if file := extract_media(media, 'video') {
			files << file
		}
	}

	post.set('count', files.len)
	return files
}

fn extract_media(media Value, key string) !Value {
	width, height := aspect_ratio(media) or {
		if value.error_name(err) != 'KeyError' {
			return err
		}
		v(0), v(0)
	}

	data := media.at(key)!
	cid := data.at('ref', r'$link') or {
		if value.error_name(err) != 'KeyError' {
			return err
		}
		data.at('cid')!
	}

	mimetype := data.at('mimeType')!
	if !mimetype.is_str() {
		return value.new_error('AttributeError', "'${mimetype.type_name()}' object has no attribute 'rpartition'")
	}
	return dict({
		'description': media.get('alt').or_(v(''))
		'width':       width
		'height':      height
		'filename':    cid
		'extension':   v(mimetype.s.all_after_last('/'))
	})
}

fn aspect_ratio(media Value) !(Value, Value) {
	aspect := media.at('aspectRatio')!
	return aspect.at('width')!, aspect.at('height')!
}

// make_post emits a post with an image of a user's profile.
fn (mut x Bluesky) make_post(actor string, kind string, emit Emit) ! {
	did := x.api.did_from_actor(actor, false)!
	profile := x.api.profile(did)!

	if !profile.has(kind) {
		return
	}
	cid := profile.at(kind)!.str().all_after_last('/').all_before('@')

	emit(dict({
		'post': dict({
			'embed':     dict({
				'images': v([
					dict({
						'alt':         v(kind)
						'image':       dict({
							r'$type':   v('blob')
							'ref':      dict({
								r'$link': v(cid)
							})
							'mimeType': v('image/jpeg')
							'size':     v(0)
						})
						'aspectRatio': dict({
							'width':  v(1000)
							'height': v(1000)
						})
					}),
				])
			})
			'author':    profile
			'record':    new_list()
			'createdAt': v('')
			'uri':       v(cid)
		})
	}))!
}

struct BlueskyUser {
	Bluesky
}

fn (mut x BlueskyUser) items() ! {
	base := '${x.root}/profile/${x.group(0)}/'
	default := if x.config('quoted', v(false)).truthy() || x.config('reposts', v(false)).truthy() {
		'posts'
	} else {
		'media'
	}
	x.dispatch_extractors([
		['BlueskyInfoExtractor', base + 'info'],
		['BlueskyAvatarExtractor', base + 'avatar'],
		['BlueskyBackgroundExtractor', base + 'banner'],
		['BlueskyPostsExtractor', base + 'posts'],
		['BlueskyRepliesExtractor', base + 'replies'],
		['BlueskyMediaExtractor', base + 'media'],
		['BlueskyVideoExtractor', base + 'video'],
		['BlueskyLikesExtractor', base + 'likes'],
	], default: [default])!
}

// BlueskyAuthorFeed is for the posts, replies, media and videos of a user.
struct BlueskyAuthorFeed {
	Bluesky
	filter string
}

fn (mut x BlueskyAuthorFeed) items() ! {
	post_items(mut x)!
}

fn (mut x BlueskyAuthorFeed) posts(emit Emit) ! {
	x.api.get_author_feed(x.group(0), x.filter, emit)!
}

struct BlueskyLikes {
	Bluesky
}

fn (mut x BlueskyLikes) items() ! {
	post_items(mut x)!
}

fn (mut x BlueskyLikes) posts(emit Emit) ! {
	if x.config('endpoint') == v('getActorLikes') {
		x.api.get_actor_likes(x.group(0), emit)!
		return
	}
	x.posts_records(x.group(0), 'app.bsky.feed.like', emit)!
}

struct BlueskyFeed {
	Bluesky
}

fn (mut x BlueskyFeed) items() ! {
	post_items(mut x)!
}

fn (mut x BlueskyFeed) posts(emit Emit) ! {
	x.api.get_feed(x.group(0), x.group(1), emit)!
}

struct BlueskyList {
	Bluesky
}

fn (mut x BlueskyList) items() ! {
	post_items(mut x)!
}

fn (mut x BlueskyList) posts(emit Emit) ! {
	x.api.get_list_feed(x.group(0), x.group(1), emit)!
}

struct BlueskyFollowing {
	Bluesky
}

fn (mut x BlueskyFollowing) items() ! {
	x.api.get_follows(x.group(0), fn [mut x] (user Value) ! {
		url := 'https://bsky.app/profile/${user.at('did')!}'
		user.set('_extractor', 'BlueskyUserExtractor')
		x.yield_queue(url, user)!
	})!
}

struct BlueskyPost {
	Bluesky
}

fn (mut x BlueskyPost) items() ! {
	post_items(mut x)!
}

fn (mut x BlueskyPost) posts(emit Emit) ! {
	for post in x.api.get_post_thread(x.group(0), x.group(1))! {
		emit(post)!
	}
}

struct BlueskyInfo {
	Bluesky
}

fn (mut x BlueskyInfo) items() ! {
	x.metadata_user = true
	x.api.did_from_actor(x.group(0), false)!
	x.yield_directory(x.user.copy())!
}

// BlueskyImage is for the avatar or banner of a user.
struct BlueskyImage {
	Bluesky
	image string
}

fn (mut x BlueskyImage) items() ! {
	post_items(mut x)!
}

fn (mut x BlueskyImage) posts(emit Emit) ! {
	x.make_post(x.group(0), x.image, emit)!
}

struct BlueskySearch {
	Bluesky
}

fn (mut x BlueskySearch) items() ! {
	post_items(mut x)!
}

fn (mut x BlueskySearch) posts(emit Emit) ! {
	query := text.unquote(x.group(0).replace('+', ' '))
	x.api.search_posts(query, value.none_, emit)!
}

struct BlueskyHashtag {
	Bluesky
}

fn (mut x BlueskyHashtag) items() ! {
	post_items(mut x)!
}

fn (mut x BlueskyHashtag) posts(emit Emit) ! {
	order := if x.has_group(1) { v(x.group(1)) } else { value.none_ }
	x.api.search_posts('#' + x.group(0), order, emit)!
}

struct BlueskyBookmark {
	Bluesky
}

fn (mut x BlueskyBookmark) items() ! {
	post_items(mut x)!
}

fn (mut x BlueskyBookmark) posts(emit Emit) ! {
	x.api.get_bookmarks(emit)!
}

// BlueskyAPI is an interface for the Bluesky API.
//
// https://docs.bsky.app/docs/category/http-reference
@[heap]
struct BlueskyAPI {
	username Value // None or an empty string without a login
	password util.Secret
	root     string
	login    bool // whether the requests need an access token
	headers  Value
mut:
	extractor &Bluesky
}

fn new_api(mut x Bluesky) !&BlueskyAPI {
	username, password := x.get_auth_info()!
	server := x.config('api-server', v(false))
	return &BlueskyAPI{
		extractor: x.bluesky()
		username:  if username != '' { v(username) } else { x.config('username') }
		password:  password
		root:      if server.truthy() {
			server.str().trim_right('/')
		} else if username != '' {
			'https://bsky.social'
		} else {
			'https://api.bsky.app'
		}
		login:     server.truthy() || username != ''
		headers:   dict({
			'Accept': v('application/json')
		})
	}
}

fn (mut a BlueskyAPI) get_actor_likes(actor string, emit Emit) ! {
	a.pagination('app.bsky.feed.getActorLikes', dict({
		'actor': v(a.did_from_actor(actor, false)!)
		'limit': v('100')
	}), emit, check_empty: true)!
}

fn (mut a BlueskyAPI) get_author_feed(actor string, filter string, emit Emit) ! {
	a.pagination('app.bsky.feed.getAuthorFeed', dict({
		'actor':  v(a.did_from_actor(actor, true)!)
		'filter': v(filter)
		'limit':  v('100')
	}), emit)!
}

fn (mut a BlueskyAPI) get_bookmarks(emit Emit) ! {
	a.pagination('app.bsky.bookmark.getBookmarks', new_dict(), emit,
		key:         'bookmarks'
		check_empty: true
	)!
}

fn (mut a BlueskyAPI) get_feed(actor string, feed string, emit Emit) ! {
	uri := 'at://${a.did_from_actor(actor, false)!}/app.bsky.feed.generator/${feed}'
	a.pagination('app.bsky.feed.getFeed', dict({
		'feed':  v(uri)
		'limit': v('100')
	}), emit)!
}

fn (mut a BlueskyAPI) get_follows(actor string, emit Emit) ! {
	a.pagination('app.bsky.graph.getFollows', dict({
		'actor': v(a.did_from_actor(actor, false)!)
		'limit': v('100')
	}), emit, key: 'follows')!
}

fn (mut a BlueskyAPI) get_list_feed(actor string, list string, emit Emit) ! {
	uri := 'at://${a.did_from_actor(actor, false)!}/app.bsky.graph.list/${list}'
	a.pagination('app.bsky.feed.getListFeed', dict({
		'list':  v(uri)
		'limit': v('100')
	}), emit)!
}

fn (mut a BlueskyAPI) get_post_thread(actor string, id string) ![]Value {
	uri := 'at://${a.did_from_actor(actor, false)!}/app.bsky.feed.post/${id}'
	depth := a.extractor.config('depth', v('0'))
	return a.get_post_thread_uri(uri, depth)!
}

fn (mut a BlueskyAPI) get_post_thread_uri(uri string, depth Value) ![]Value {
	first := a.call('app.bsky.feed.getPostThread', dict({
		'uri':          v(uri)
		'depth':        depth
		'parentHeight': v('0')
	}), '')!.at('thread')!

	mut posts := [first]
	for index := 0; index < posts.len; index++ {
		if posts[index].has('replies') {
			posts << posts[index].at('replies')!.iter()!
		}
	}
	return posts
}

fn (mut a BlueskyAPI) get_profile(did string) !Value {
	return a.call('app.bsky.actor.getProfile', dict({
		'actor': v(did)
	}), '')!
}

// profile is the cached get_profile().
fn (mut a BlueskyAPI) profile(did string) !Value {
	return a.extractor.cache('bluesky.get_profile-${did}', fn [mut a, did] () !Value {
		return a.get_profile(did)!
	})!
}

fn (mut a BlueskyAPI) list_records(actor string, collection string, emit Emit) ! {
	actor_did := a.did_from_actor(actor, false)!
	service := a.service(actor_did)!
	a.pagination('com.atproto.repo.listRecords', dict({
		'repo':       v(actor_did)
		'collection': v(collection)
		'limit':      v('100')
	}), emit, key: 'records', root: service)!
}

fn (mut a BlueskyAPI) resolve_handle(handle string) !Value {
	return a.call('com.atproto.identity.resolveHandle', dict({
		'handle': v(handle)
	}), '')!.at('did')!
}

fn (mut a BlueskyAPI) service_endpoint(did string) Value {
	url := if did.starts_with('did:web:') {
		'https://${did[8..]}/.well-known/did.json'
	} else {
		'https://plc.directory/' + did
	}
	return a.data_server(url) or { v('https://bsky.social') }
}

fn (mut a BlueskyAPI) data_server(url string) !Value {
	data := a.extractor.request_json(url)!
	for service in data.at('service')!.iter()! {
		if service.at('type')! == v('AtprotoPersonalDataServer') {
			return service.at('serviceEndpoint')!
		}
	}
	return error('no personal data server')
}

// service is the cached service_endpoint().
fn (mut a BlueskyAPI) service(did string) !string {
	return a.extractor.cache('bluesky.service_endpoint-${did}', fn [mut a, did] () !Value {
		return a.service_endpoint(did)
	})!.str()
}

fn (mut a BlueskyAPI) search_posts(query string, sort Value, emit Emit) ! {
	a.pagination('app.bsky.feed.searchPosts', dict({
		'q':     v(query)
		'limit': v('100')
		'sort':  sort
	}), emit, key: 'posts')!
}

fn (mut a BlueskyAPI) did_from_actor(actor string, user_did bool) !string {
	did := if actor.starts_with('did:') {
		actor
	} else {
		a.extractor.cache('bluesky.resolve_handle-${actor}', fn [mut a, actor] () !Value {
			return a.resolve_handle(actor)!
		})!.str()
	}

	mut extr := a.extractor
	if user_did && !extr.config('reposts', v(false)).truthy() {
		extr.user_did = did
	}
	if extr.metadata_user {
		extr.user = a.profile(did)!
		extr.user.set('instance', instance_of(extr.user.at('handle')!.str()))
	}

	return did
}

fn (mut a BlueskyAPI) authenticate() ! {
	if !a.login {
		return
	}
	a.headers.set('Authorization', a.extractor.cache('bluesky._authenticate_impl-${a.username}', fn [mut a] () !Value {
		return a.authenticate_impl()!
	},
		exp: 3600
		mem: false
	)!)
}

fn (mut a BlueskyAPI) authenticate_impl() !Value {
	refresh_token := a.extractor.cache('bluesky._refresh_token_cache-${a.username}',
		refresh_token_cache,
		mem: false
	)!
	mut endpoint := ''
	mut headers := map[string]string{}
	mut json := value.none_
	if refresh_token.truthy() {
		a.extractor.log.info('Refreshing access token for ${a.username}')
		endpoint = 'com.atproto.server.refreshSession'
		headers['Authorization'] = 'Bearer ${refresh_token}'
	} else {
		a.extractor.log.info('Logging in as ${a.username}')
		endpoint = 'com.atproto.server.createSession'
		json = dict({
			'identifier': a.username
			'password':   if a.password.is_set() { v(a.password.str()) } else { value.none_ }
		})
	}

	url := '${a.root}/xrpc/${endpoint}'
	mut data := value.none_
	for {
		response := a.extractor.request(url,
			method:  'POST'
			headers: headers
			json:    json
			fatal:   .none_
		)!
		data = response.json()!

		if data.get('error') == v('AuthFactorTokenRequired') {
			token := a.extractor.input_value('${data.get_or('message', 'Login Code')}: ')!
			if json.is_none() {
				return value.new_error('TypeError', "'NoneType' object does not support item assignment")
			}
			json.set('authFactorToken', token)
		} else if response.status != 200 {
			a.extractor.log.debug('Server response: ${data}')
			return exception.authentication('"${data.get('error')}: ${data.get('message')}"')
		} else {
			break // success
		}
	}

	a.extractor.cache_update('bluesky._refresh_token_cache-${a.username}', data.at('refreshJwt')!,
		exp: 84 * 86400
	)
	return v('Bearer ${data.at('accessJwt')!}')
}

// call calls an endpoint of the API; `server` is '' for the default one.
fn (mut a BlueskyAPI) call(endpoint string, params Value, server string) !Value {
	root := if server == '' { a.root } else { server }
	url := '${root}/xrpc/${endpoint}'

	for {
		a.authenticate()!
		response := a.extractor.request(url, params: params, headers: a.headers, fatal: .none_)!

		if response.status < 400 {
			return response.json()!
		}
		if response.status == 429 {
			until := if reset := response.headers.get('RateLimit-Reset') {
				v(reset)
			} else {
				value.none_
			}
			a.extractor.wait(until: until)!
			continue
		}

		reason := api_error(response) or { '${response.status} ${response.reason}' }
		a.extractor.log.debug('Server response: ${response.text()}')
		return exception.abort('API request failed (${reason})')
	}
	return error('unreachable')
}

fn api_error(response &http.Response) !string {
	data := response.json()!
	return "'${data.at('error')!}: ${data.at('message')!}'"
}

@[params]
struct PaginationArgs {
	key         string = 'feed'
	root        string
	check_empty bool
}

fn (mut a BlueskyAPI) pagination(endpoint string, params Value, emit Emit, o PaginationArgs) ! {
	for {
		data := a.call(endpoint, params, o.root)!

		items := data.at(o.key)!
		if o.check_empty && !items.truthy() {
			return
		}
		for item in items.arr() {
			emit(item)!
		}

		cursor := data.get('cursor')
		if !cursor.truthy() {
			return
		}
		params.set('cursor', cursor)
	}
}

// refresh_token_cache has the token that the last login got.
fn refresh_token_cache() !Value {
	return value.none_
}
