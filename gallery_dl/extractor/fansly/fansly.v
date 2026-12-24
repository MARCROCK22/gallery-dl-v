// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fansly.com/
module fansly

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?fansly\.com'

// site is what the classes have in common.
const site = Class{
	category:      'fansly'
	directory_fmt: ['{category}', '{account[username]} ({account[id]})']
	filename_fmt:  '{id}_{num}_{file[id]}.{extension}'
	archive_fmt:   '{file[id]}'
	root:          'https://fansly.com'
}

pub const classes = [
	Class{
		...site
		name:        'FanslyPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'https://fansly.com/post/1234567890'
		new:         fn () Site {
			return &FanslyPost{}
		}
	},
	Class{
		...site
		name:        'FanslyHomeExtractor'
		subcategory: 'home'
		pattern:     base_pattern + r'/home(?:/(?:subscribed()|list/(\d+)))?'
		example:     'https://fansly.com/home'
		new:         fn () Site {
			return &FanslyHome{}
		}
	},
	Class{
		...site
		name:        'FanslyListExtractor'
		subcategory: 'list'
		pattern:     base_pattern + r'/lists/(\d+)'
		example:     'https://fansly.com/lists/1234567890'
		new:         fn () Site {
			return &FanslyList{}
		}
	},
	Class{
		...site
		name:        'FanslyListsExtractor'
		subcategory: 'lists'
		pattern:     base_pattern + '/lists'
		example:     'https://fansly.com/lists'
		new:         fn () Site {
			return &FanslyLists{}
		}
	},
	Class{
		...site
		name:        'FanslyCreatorPostsExtractor'
		subcategory: 'creator-posts'
		pattern:     base_pattern + r'/([^/?#]+)/posts(?:/wall/(\d+))?'
		example:     'https://fansly.com/CREATOR/posts'
		new:         fn () Site {
			return &FanslyCreator{}
		}
	},
	Class{
		...site
		name:        'FanslyCreatorMediaExtractor'
		subcategory: 'creator-media'
		pattern:     base_pattern + r'/([^/?#]+)/media(?:/wall/(\d+))?'
		example:     'https://fansly.com/CREATOR/media'
		new:         fn () Site {
			return &FanslyCreator{
				media: true
			}
		}
	},
]

// Fansly is the base of the fansly extractors.
struct Fansly {
	extractor.Extractor
mut:
	api      &FanslyAPI = unsafe { nil }
	previews bool
	formats  Value // a list, or None for all formats
}

// PostSite is a site whose items() is post_items().
interface PostSite {
	Site
mut:
	fansly() &Fansly
	posts(emit Emit) !
}

fn (mut x Fansly) fansly() &Fansly {
	return unsafe { &x }
}

fn (mut x Fansly) init() ! {
	x.api = new_api(mut x)
	x.previews = x.config('previews', v(true)).truthy()

	fmts := x.config('formats')
	if fmts.truthy() {
		x.formats = value.list(fmts.iter()!)
	}
}

// post_items is FanslyExtractor.items().
fn post_items(mut s PostSite) ! {
	mut x := s.fansly()
	s.posts(fn [mut x] (post Value) ! {
		files := x.extract_files(post)!
		post.set('count', files.len)
		post.set('date', dt.parse_ts(post.at('createdAt')!))

		x.yield_directory(post)!
		for i, file in files {
			post.set('num', i + 1)
			post.update(file)
			url := file.at('url')!.str()
			x.yield_url(url, text.nameext_from_url(url, post))!
		}
	})!
}

fn (mut x Fansly) extract_files(post Value) ![]Value {
	if !post.has('attachments') {
		return []
	}

	if post.has('_extra') {
		extra := post.pop('_extra')
		media := by_id(x.api.account_media(extra)!)!
		attachments := post.at('attachments')!
		for mid in extra.arr() {
			if media.has(mid.str()) {
				attachments.push(media.at(mid.str())!)
			}
		}
	}

	mut files := []Value{}
	for attachment in post.pop('attachments').iter()! {
		if file := x.extract_attachment(post, attachment, false) {
			if file.is_dict() {
				files << file
			}
		} else {
			x.log.traceback(err)
			x.log.error('${post.at('id')!}/${attachment.get('id')}, Failed to extract media (${exception.name(err)}: ${err.msg()})')
		}
	}
	return files
}

// extract_attachment is the file of an attachment, or None if there is no format for it.
fn (mut x Fansly) extract_attachment(post Value, attachment Value, preview bool) !Value {
	media := attachment.at(if preview { 'preview' } else { 'media' })!

	variants := new_list()
	variants.extend(pop(media, 'variants')!)
	if media.get('locations').truthy() {
		variants.push(media)
	}

	variant := best_format(x.formats_of(variants)!) or {
		if x.previews && attachment.has('preview') && !preview {
			x.log.info('${post.at('id')!}/${attachment.at('id')!}: Downloading Preview')
			return x.extract_attachment(post, attachment, true)!
		}
		x.log.warning('${post.at('id')!}/${attachment.at('id')!}: No format available')
		return value.none_
	}

	mime := variant.at('mimetype')!
	location := pop(variant, 'locations')!.idx(0)!
	if variant.has('metadata') {
		metadata := variant.pop('metadata')
		if metadata.is_str() {
			variant.update(util.json_loads(metadata.s) or { value.none_ })
		}
	}

	file := variant.merge(dict({
		'preview':      v(preview)
		'format':       variant.at('type')!
		'date':         v(dt.parse_ts(media.at('createdAt')!))
		'date_updated': v(dt.parse_ts(media.at('updatedAt')!))
	}))

	if location.has('metadata') {
		// manifest
		meta := location.at('metadata')!
		file.set('type', 'video')

		mut fallback := []Value{}
		if url := first_location(media) {
			fallback << url
		}

		return dict({
			'file':                   file
			'url':                    v('ytdl:' + location.at('location')!.to_str()!)
			'_fallback':              v(fallback)
			'_ytdl_manifest':         v(if mime == v('application/dash+xml') {
				'dash'
			} else {
				'hls'
			})
			'_ytdl_manifest_cookies': v([
				v([v('CloudFront-Key-Pair-Id'), meta.at('Key-Pair-Id')!]),
				v([v('CloudFront-Signature'), meta.at('Signature')!]),
				v([v('CloudFront-Policy'), meta.at('Policy')!]),
			])
		})
	}
	file.set('type', if mime.as_str('startswith')!.starts_with('image/') {
		'image'
	} else {
		'video'
	})
	return dict({
		'file': file
		'url':  location.at('location')!
	})
}

// formats_of are the width, type and data of the variants that can be downloaded.
fn (x &Fansly) formats_of(variants Value) ![]Value {
	mut formats := []Value{}
	for variant in variants.arr() {
		if !variant.get('locations').truthy() {
			continue
		}
		type_ := variant.at('type')!
		if !type_.truthy() || !(x.formats.is_none() || x.formats.contains(type_)) {
			continue
		}
		width := variant.at('width')!
		n := type_.to_int()!.int()
		formats << value.tuple([width, v(if n > 256 { n - 500 } else { n }), variant])
	}
	return formats
}

// best_format is the variant with the largest width and type; none if there is none, or if two of
// them have the same: Python does not compare the dicts of these.
fn best_format(formats []Value) ?Value {
	mut best := formats[0] or { return none }
	for format in formats[1..] {
		order := format.compare(best) or { return none }
		if order > 0 {
			best = format
		}
	}
	return best.idx(2) or { return none }
}

fn first_location(media Value) !Value {
	return media.at('locations')!.idx(0)!.at('location')!
}

// pop is d.pop(key), which has no default.
fn pop(d Value, key string) !Value {
	if !d.is_dict() {
		return value.new_error('AttributeError', "'${d.type_name()}' object has no attribute 'pop'")
	}
	val := d.at(key)!
	d.delete(key)
	return val
}

// by_id is a dict of the objects of a list by their IDs.
fn by_id(items Value) !Value {
	res := new_dict()
	for item in items.iter()! {
		res.set(item.at('id')!.str(), item)
	}
	return res
}

struct FanslyPost {
	Fansly
}

fn (mut x FanslyPost) items() ! {
	post_items(mut x)!
}

fn (mut x FanslyPost) posts(emit Emit) ! {
	for post in x.api.post(x.group(0))!.iter()! {
		emit(post)!
	}
}

struct FanslyHome {
	Fansly
}

fn (mut x FanslyHome) items() ! {
	post_items(mut x)!
}

fn (mut x FanslyHome) posts(emit Emit) ! {
	if x.has_group(0) {
		x.api.timeline_home('1', '', emit)!
	} else {
		x.api.timeline_home('0', x.group(1), emit)!
	}
}

struct FanslyList {
	Fansly
}

fn (mut x FanslyList) items() ! {
	base := x.root + '/'
	x.api.lists_itemsnew(x.group(0), '3', fn [mut x, base] (account Value) ! {
		account.set('_extractor', 'FanslyCreatorPostsExtractor')
		url := '${base}${account.at('username')!}/posts'
		x.yield_queue(url, account)!
	})!
}

struct FanslyLists {
	Fansly
}

fn (mut x FanslyLists) items() ! {
	base := x.root + '/lists/'
	for list in x.api.lists_account()!.iter()! {
		list.set('_extractor', 'FanslyListExtractor')
		url := '${base}${list.at('id')!}#${list.at('label')!}'
		x.yield_queue(url, list)!
	}
}

// FanslyCreator is for the posts or the media of a creator.
struct FanslyCreator {
	Fansly
	media bool
}

fn (mut x FanslyCreator) items() ! {
	post_items(mut x)!
}

// posts is FanslyExtractor.posts().
fn (mut x FanslyCreator) posts(emit Emit) ! {
	creator, wall_id := x.group(0), x.group(1)
	account := x.api.account(creator)!
	mut walls := account.at('walls')!.iter()!

	if wall_id != '' {
		mut found := []Value{}
		for wall in walls {
			if wall.at('id')! == v(wall_id) {
				found << wall
				break
			}
		}
		if found.len == 0 {
			return exception.not_found('wall')
		}
		walls = found.clone()
	}

	for wall in walls {
		x.kwdict.set('wall', wall)
		x.posts_wall(account, wall, emit)!
	}
}

fn (mut x FanslyCreator) posts_wall(account Value, wall Value, emit Emit) ! {
	if x.media {
		x.api.mediaoffers_location(account.at('id')!, wall.at('id')!, emit)!
	} else {
		x.api.timeline_new(account.at('id')!, wall.at('id')!, emit)!
	}
}

const api_root = 'https://apiv3.fansly.com'

@[heap]
struct FanslyAPI {
	headers Value
mut:
	extractor &Fansly
}

fn new_api(mut x Fansly) &FanslyAPI {
	headers := new_dict()

	token := x.config('token')
	if token.truthy() {
		headers.set('authorization', token)
		x.log.debug("Using authorization 'token' ${value.slice(token.str(), 0, 5)}...")
	} else {
		x.log.warning("No 'token' provided")
	}
	return &FanslyAPI{
		extractor: x.fansly()
		headers:   headers
	}
}

fn (mut a FanslyAPI) account(creator string) !Value {
	if creator.starts_with('id:') {
		return a.account_by_id(creator[3..])!
	}
	return a.account_by_username(creator)!
}

fn (mut a FanslyAPI) account_by_username(username string) !Value {
	endpoint := '/v1/account'
	params := dict({
		'usernames': v(username)
	})
	return a.call(endpoint, params)!.idx(0)!
}

fn (mut a FanslyAPI) account_by_id(account_id string) !Value {
	endpoint := '/v1/account'
	params := dict({
		'ids': v(account_id)
	})
	return a.call(endpoint, params)!.idx(0)!
}

fn (mut a FanslyAPI) accounts_by_id(account_ids []string) !Value {
	endpoint := '/v1/account'
	return a.batch_ids(endpoint, account_ids)!
}

fn (mut a FanslyAPI) account_media(media_ids Value) !Value {
	endpoint := '/v1/account/media'
	return a.batch_ids(endpoint, media_ids.strings())!
}

fn (mut a FanslyAPI) lists_account() !Value {
	endpoint := '/v1/lists/account'
	params := dict({
		'itemId': v('')
	})
	return a.call(endpoint, params)!
}

fn (mut a FanslyAPI) lists_itemsnew(list_id string, sort string, emit Emit) ! {
	endpoint := '/v1/lists/itemsnew'
	params := dict({
		'listId':   v(list_id)
		'limit':    v(50)
		'after':    value.none_
		'sortMode': v(sort)
	})
	a.pagination_list(endpoint, params, emit)!
}

fn (mut a FanslyAPI) mediaoffers_location(account_id Value, wall_id Value, emit Emit) ! {
	endpoint := '/v1/mediaoffers/location'
	params := dict({
		'locationId':   wall_id
		'locationType': v('1002')
		'accountId':    account_id
		'mediaType':    v('')
		'before':       v('')
		'after':        v('0')
		'limit':        v('30')
		'offset':       v('0')
	})
	a.pagination_media(endpoint, params, emit)!
}

fn (mut a FanslyAPI) post(post_id string) !Value {
	endpoint := '/v1/post'
	params := dict({
		'ids': v(post_id)
	})
	return a.update_posts(a.call(endpoint, params)!)!
}

// timeline_home emits the posts of a list, or those of a mode if there is no list.
fn (mut a FanslyAPI) timeline_home(mode string, list_id string, emit Emit) ! {
	endpoint := '/v1/timeline/home'
	params := dict({
		'before': v('0')
		'after':  v('0')
	})
	if list_id == '' {
		params.set('mode', mode)
	} else {
		params.set('listId', list_id)
	}
	a.pagination(endpoint, params, emit)!
}

fn (mut a FanslyAPI) timeline_new(account_id Value, wall_id Value, emit Emit) ! {
	endpoint := '/v1/timelinenew/${account_id}'
	params := dict({
		'before':        v('0')
		'after':         v('0')
		'wallId':        wall_id
		'contentSearch': v('')
	})
	a.pagination(endpoint, params, emit)!
}

fn (mut a FanslyAPI) update_posts(response Value) !Value {
	accounts := by_id(response.at('accounts')!)!
	media := by_id(response.at('accountMedia')!)!
	bundles := by_id(response.at('accountMediaBundles')!)!

	posts := response.at('posts')!
	for post in posts.iter()! {
		if post.has('accountId') {
			account_id := post.pop('accountId').str()
			if accounts.has(account_id) {
				post.set('account', accounts.at(account_id)!)
			}
		}

		extra := new_list()
		attachments := new_list()
		for attachment in post.at('attachments')!.iter()! {
			if !attachment.has('contentId') {
				attachments.push(attachment)
				continue
			}
			cid := attachment.at('contentId')!.str()

			if media.has(cid) {
				attachments.push(media.at(cid)!)
			} else if bundles.has(cid) {
				bundle := bundles.at(cid, 'bundleContent')!
				sorted := expr.sort_values(bundle.iter()!, value.func('key', fn (args []Value) !Value {
					return args[0].at('pos')!
				}), false)!
				for c in sorted {
					mid := c.at('accountMediaId')!
					if media.has(mid.str()) {
						attachments.push(media.at(mid.str())!)
					} else {
						extra.push(mid)
						post.set('_extra', extra)
					}
				}
			} else {
				a.extractor.log.warning("${post.at('id')!}: Unhandled 'contentId' ${cid}")
			}
		}
		post.set('attachments', attachments)
	}

	return posts
}

fn (mut a FanslyAPI) update_media(items Value, response Value) !Value {
	by_ids := by_id(response.at('posts')!)!

	posts := new_list()
	for item in items.iter()! {
		posts.push(by_ids.at(item.at('correlationId')!.str())!)
	}
	response.set('posts', posts)

	return a.update_posts(response)!
}

fn (mut a FanslyAPI) update_items(items Value) ![]Value {
	mut ids := []string{}
	for item in items.iter()! {
		ids << item.at('id')!.str()
	}
	accounts := by_id(a.accounts_by_id(ids)!)!
	mut res := []Value{}
	for id in ids {
		res << accounts.at(id)!
	}
	return res
}

fn (mut a FanslyAPI) call(endpoint string, params Value) !Value {
	url := '${api_root}/api${endpoint}'
	params.set('ngsw-bypass', 'true')
	a.headers.set('fansly-client-ts', i64(dt.time() * 1000).str())

	return a.extractor.request_json(url, params: params, headers: a.headers)!.at('response')!
}

fn (mut a FanslyAPI) pagination(endpoint string, params Value, emit Emit) ! {
	for {
		response := a.call(endpoint, params)!

		if !response.get('posts').truthy() {
			return
		}
		posts := a.update_posts(response)!.iter()!
		for post in posts {
			emit(post)!
		}
		mut before := posts[0].at('id')!
		for post in posts[1..] {
			id := post.at('id')!
			if id.compare(before)! < 0 {
				before = id
			}
		}
		params.set('before', before)
	}
}

fn (mut a FanslyAPI) pagination_list(endpoint string, params Value, emit Emit) ! {
	for {
		response := a.call(endpoint, params)!

		if !response.truthy() {
			return
		}
		for account in a.update_items(response)! {
			emit(account)!
		}
		params.set('after', response.idx(-1)!.at('sortId')!)
	}
}

fn (mut a FanslyAPI) pagination_media(endpoint string, params Value, emit Emit) ! {
	for {
		response := a.call(endpoint, params)!

		data := response.get('data')
		if !data.truthy() {
			return
		}
		for post in a.update_media(data, response.at('aggregationData')!)!.iter()! {
			emit(post)!
		}
		params.set('before', data.idx(-1)!.at('id')!)
	}
}

// batch_ids requests the objects with these IDs, 64 at a time.
fn (mut a FanslyAPI) batch_ids(endpoint string, ids []string) !Value {
	batch := 64
	mut results := new_list()
	for i := 0; i < ids.len; i += batch {
		items := a.call(endpoint, dict({
			'ids': v(ids#[i..i + batch].join(','))
		}))!
		if results.truthy() {
			results.extend(items)
		} else {
			results = items
		}
	}
	return results
}
