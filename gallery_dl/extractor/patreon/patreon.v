// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.patreon.com/
module patreon

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Extractor, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { DateTime, Emit, Value, new_dict, new_list, v }

// site is what the classes have in common.
const site = Class{
	category:       'patreon'
	directory_fmt:  ['{category}', '{creator[full_name]}']
	filename_fmt:   '{id}_{title}_{num:>02}.{extension}'
	archive_fmt:    '{id}_{num}'
	root:           'https://www.patreon.com'
	cookies_domain: '.patreon.com'
	useragent:      'Patreon/126.24.0.9 (Android; Android 14; Scale/2.10)'
}

pub const classes = [
	Class{
		...site
		name:          'PatreonCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{creator[full_name]}', 'Collections',
			'{collection[title]} ({collection[id]})']
		pattern:       r'(?:https?://)?(?:www\.)?patreon\.com/collection/(\d+)'
		example:       'https://www.patreon.com/collection/12345'
		new:           fn () Site {
			return &PatreonCollection{}
		}
	},
	Class{
		...site
		name:        'PatreonPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?(?:www\.)?patreon\.com/(?:[^/?#]+/)?posts/(?:[^/?#]*-)?(\d+)'
		example:     'https://www.patreon.com/posts/TITLE-12345'
		new:         fn () Site {
			return &PatreonPost{}
		}
	},
	Class{
		...site
		name:        'PatreonCreatorExtractor'
		subcategory: 'creator'
		pattern:     r'(?:https?://)?(?:www\.)?patreon\.com/(?!(?:home|create|login|signup|search|posts|messages)(?:$|[/?#]))(?:profile/creators|(?:cw?/)?([^/?#]+)(?:/posts)?)/?(?:\?([^#]+))?'
		example:     'https://www.patreon.com/c/USER'
		new:         fn () Site {
			return &PatreonCreator{}
		}
	},
	Class{
		...site
		name:        'PatreonUserExtractor'
		subcategory: 'user'
		pattern:     r'(?:https?://)?(?:www\.)?patreon\.com/home$'
		example:     'https://www.patreon.com/home'
		new:         fn () Site {
			return &PatreonUser{}
		}
	},
]

// State is what upstream keeps in the class PatreonExtractor itself.
@[heap]
struct State {
mut:
	warning bool = true
}

const state_ = &State{}

fn state() &State {
	return unsafe { state_ }
}

// File is what upstream's file generators yield.
struct File {
	kind string
	file Value
	url  string
	name Value
}

type EmitFile = fn (File) !

struct Patreon {
	Extractor
mut:
	images_fmt string  // '' for 'download_url'
	cursor     string  // '' where upstream has None
	no_cursor  bool    // update_cursor() does nothing
	start      ?string // what init_cursor() returns instead of the option
}

fn (mut x Patreon) init() ! {
	if !x.cookies_check(['session_id'], subdomains: true) {
		mut s := state()
		if s.warning {
			s.warning = false
			x.log.warning("no 'session_id' cookie set")
		}
	}

	format_images := x.config('format-images')
	if format_images.truthy() {
		x.images_fmt = format_images.str()
	}

	x.cursor = ''
}

// post_items is items() with the posts() of a class.
fn (mut x Patreon) post_items(posts fn (Emit) !) ! {
	generators := build_file_generators(x.config('files'))!

	posts(fn [mut x, generators] (post Value) ! {
		x.yield_directory(post)!
		if !post.get_or('current_user_can_view', true).truthy() {
			x.log.warning('Not allowed to view post ${post.at('id')!}')
			return
		}
		x.post_files(post, generators)!
	})!
}

fn (mut x Patreon) post_files(post Value, generators []string) ! {
	post.set('num', 0)
	hashes := new_list()
	emit := fn [mut x, post, hashes] (f File) ! {
		mut url := f.url
		fhash := filehash(url)
		if fhash == '' || !hashes.contains(fhash) {
			hashes.push(fhash)
			post.set('hash', fhash)
			post.set('type', f.kind)
			post.set('file', f.file)
			post.set('num', post.get('num').int() + 1)
			text.nameext_from_url(if f.name.is_str() { f.name.s } else { '' }, post)
			if text.ext_from_url(url) == 'm3u8' {
				url = 'ytdl:' + url
				headers := v({
					'referer': x.root + '/'
				})
				post.set('_ytdl_manifest', 'hls')
				post.set('_ytdl_manifest_headers', headers)
				post.set('_ytdl_extra', value.dict({
					'http_headers': headers
				}))
				post.set('extension', 'mp4')
			}
			x.yield_url(url, post)!
		} else {
			x.log.debug('skipping ${url} (${fhash} ${f.kind})')
		}
	}

	for generator in generators {
		match generator {
			'images' { x.images(post, emit)! }
			'image_large' { x.image_large(post, emit)! }
			'attachments' { x.attachments(post, emit)! }
			'postfile' { x.postfile(post, emit)! }
			else { x.content(post, emit)! }
		}
	}
}

fn (mut x Patreon) finalize(status int) ! {
	if status != 0 && x.cursor != '' {
		x.log.info("Use '-o cursor=${x.cursor}' to continue downloading from the current position")
	}
}

fn (mut x Patreon) postfile(post Value, emit EmitFile) ! {
	postfile := post.get('post_file')
	if postfile.truthy() {
		url := postfile.at('url')!
		mut name := postfile.get('name')
		if !name.truthy() {
			name = if url.as_str('startswith')!.starts_with('https://stream.mux.com/') {
				url
			} else {
				x.name_of(value.none_, url.s)!
			}
		}
		emit(File{'postfile', postfile, url.as_str('partition')!, name})!
	}
}

fn (mut x Patreon) images(post Value, emit EmitFile) ! {
	for image in post.get('images').arr() {
		url := x.images_url(image)
		if url.truthy() {
			name := x.name_of(image.get('file_name'), url.str())!
			emit(File{'image', image, url.str(), name})!
		}
	}
}

// images_url is upstream's _images_url_fmt() when there is a 'format-images' option, else its
// _images_url().
fn (x &Patreon) images_url(image Value) Value {
	if x.images_fmt != '' {
		return image.at('image_urls', x.images_fmt) or { image.get('download_url') }
	}
	return image.get('download_url')
}

fn (mut x Patreon) image_large(post Value, emit EmitFile) ! {
	image := post.get('image')
	if image.truthy() {
		url := image.get('large_url')
		if url.truthy() {
			name := x.name_of(image.get('file_name'), url.str())!
			emit(File{'image_large', image, url.str(), name})!
		}
	}
}

fn (mut x Patreon) attachments(post Value, emit EmitFile) ! {
	for attachment in post.get('attachments').arr() {
		url := x.request_location(attachment.at('url')!.str(), fatal: .no)!
		if url != '' {
			emit(File{'attachment', attachment, url, attachment.at('name')!})!
		}
	}

	for attachment in post.get('attachments_media').arr() {
		url := attachment.get('download_url')
		if url.truthy() {
			emit(File{'attachment', attachment, url.str(), attachment.at('file_name')!})!
		}
	}
}

fn (mut x Patreon) content(post Value, emit EmitFile) ! {
	content := post.get('content')
	if content.truthy() {
		pattern := re.re(r'><(?:figure><img|video|audio) src="([^"]+)([^>]*)')
		for groups in pattern.findall_groups(content.str()) {
			url := text.unescape(groups[0])
			if url.starts_with('https://www.patreon.com/api/media/') {
				media := x.media_file(url) or {
					x.log.debug('Failed to extract media file ${url.all_after_last('/')} (${exception.name(err)}: ${err.msg()})')
					continue
				}
				emit(media)!
			} else {
				data := v({
					'media_id': text.extr(groups[1], 'media_id="', '"')
				})
				emit(File{'content', data, url, x.name_of(value.none_, url)!})!
			}
		}
	}
}

fn (mut x Patreon) media_file(api_url string) !File {
	data := x.request_json(api_url)!
	attr := data.at('data', 'attributes')!
	mut url := attr.get('download_url')
	if !url.truthy() {
		url = attr.at('display', 'url')!
	}
	return File{'content', data, url.str(), attr.get('file_name').or_(url)}
}

fn (mut x Patreon) pagination(first string, emit Emit) ! {
	headers := {
		'Content-Type': 'application/vnd.api+json'
	}
	mut url := first

	for url != '' {
		x.update_cursor(url)
		url = text.ensure_http_scheme(url)
		posts := x.request_json(url, headers: headers)!

		if posts.has('included') {
			included := transform(posts.at('included')!)!
			for post in posts.at('data')!.iter()! {
				emit(x.process(post, included)!)!
			}
		}

		if !posts.has('links') {
			break
		}
		url = posts.at('links')!.get('next').or_(v('')).str()
	}

	x.update_cursor('')
}

fn (mut x Patreon) init_cursor() string {
	if start := x.start {
		return start
	}
	cursor := x.config('cursor', v(true))
	if cursor.truthy() {
		return if cursor.is_bool() { '' } else { cursor.str() }
	}
	x.no_cursor = true
	return ''
}

fn (mut x Patreon) update_cursor(url string) {
	if x.no_cursor {
		return
	}
	_, _, query := text.partition(url, '?')
	// V bug: https://github.com/vlang/v/issues/35902 (`parse_query(query).get_or(...)`)
	params := text.parse_query(query)
	x.cursor = params.get_or('page[cursor]', '').str()
	if x.cursor != '' {
		x.log.debug('Cursor: ${x.cursor}')
	}
}

// process processes and extends a 'post' object.
fn (mut x Patreon) process(post Value, included Value) !Value {
	attr := post.at('attributes')!
	attr.set('id', text.parse_int(post.at('id')!))

	relationships := post.at('relationships')!
	attr.set('images', files(post, included, 'images')!)
	attr.set('attachments', files(post, included, 'attachments')!)
	attr.set('attachments_media', files(post, included, 'attachments_media')!)
	attr.set('date', dt.parse_iso(attr.at('published_at')!))

	attr.set('campaign', campaign(relationships, included) or { value.none_ })

	tags := relationships.get('user_defined_tags')
	post_tags := new_list()
	if tags.truthy() {
		for tag in tags.at('data')!.iter()! {
			if tag.at('type')! == v('post_tag') {
				post_tags.push(tag.at('id')!.as_str('replace')!.replace('user_defined;', ''))
			}
		}
	}
	attr.set('tags', post_tags)

	user := relationships.at('user')!
	url := user.at('links', 'related')!.str()
	mut creator := x.cache('patreon._user-${url}', fn [mut x, url] () !Value {
		return x.user(url)!
	})!
	if !creator.truthy() {
		creator = lookup(included, 'user', user.at('data', 'id')!)!
	}
	attr.set('creator', creator)

	if !attr.get('content').truthy() {
		cjs := attr.pop('content_json_string')
		if cjs.truthy() {
			if html := to_html(cjs) {
				attr.set('content', html)
			} else {
				x.log.traceback(err)
				x.log.warning('${attr.get('id')}: Failed to parse content_json_string (${exception.name(err)}: ${err.msg()})')
			}
		}
	}

	return attr
}

fn campaign(relationships Value, included Value) !Value {
	return lookup(included, 'campaign', relationships.at('campaign', 'data', 'id')!)!
}

// transform transforms 'included' into an easier to handle format.
fn transform(included Value) !Value {
	result := new_dict()
	for inc in included.iter()! {
		result.setdefault(inc.at('type')!.str(), new_dict()).set(inc.at('id')!.str(),
			inc.at('attributes')!)
	}
	return result
}

// lookup is `included[kind][id]` of upstream's defaultdict.
fn lookup(included Value, kind string, id Value) !Value {
	return included.get_or(kind, new_dict()).at(id.str())!
}

// files builds a list of files.
fn files(post Value, included Value, key string) !Value {
	res := new_list()
	list := post.at('relationships')!.get(key)
	if list.truthy() && list.get('data').truthy() {
		for file in list.get('data').iter()! {
			res.push(lookup(included, file.at('type')!.str(), file.at('id')!)!)
		}
	}
	return res
}

// user fetches user information.
fn (mut x Patreon) user(url string) !Value {
	response := x.request(url, fatal: .no)!
	if response.status >= 400 {
		return value.none_
	}
	user := response.json()!.at('data')!
	attr := user.at('attributes')!
	attr.set('id', user.at('id')!)
	attr.set('date', dt.parse_iso(attr.at('created')!))
	return attr
}

fn (mut x Patreon) collection(collection_id string) !Value {
	url := '${x.root}/api/collection/${collection_id}'
	data := x.request_json(url)!
	coll := data.at('data')!
	attr := coll.at('attributes')!
	attr.set('id', coll.at('id')!)
	attr.set('date', dt.parse_iso(attr.at('created_at')!))
	return attr
}

// filename fetches the filename from an URL's Content-Disposition header.
fn (mut x Patreon) filename(url string) !string {
	response := x.request(url, method: 'HEAD', fatal: .no)!
	return text.filename_from_contentdisposition(response.headers.get_or('content-disposition',
		''))
}

// name_of is `file_name or self._filename(url) or url`.
fn (mut x Patreon) name_of(file_name Value, url string) !Value {
	if file_name.truthy() {
		return file_name
	}
	return v(x.filename(url)!).or_(v(url))
}

// filehash extracts the MD5 hash from a download URL.
fn filehash(url string) string {
	parts := url.all_before('?').split('/')

	for part in parts.reverse() {
		if part.len_utf8() == 32 {
			return part
		}
	}
	return ''
}

// build_url takes the result of order() as `order`, because a collection has its own.
fn (mut x Patreon) build_url(endpoint string, order string, query string) string {
	return 'https://www.patreon.com/api/${endpoint}' +
		'?include=campaign,access_rules,attachments,attachments_media,' +
		'audio,images,media,native_video_insights,poll.choices,' +
		'poll.current_user_responses.user,' + 'poll.current_user_responses.choice,' +
		'poll.current_user_responses.poll,' + 'user,user_defined_tags,ti_checks' +
		'&fields[campaign]=currency,show_audio_post_download_links,' +
		'avatar_photo_url,avatar_photo_image_urls,earnings_visibility,' +
		'is_nsfw,is_monthly,name,url' +
		'&fields[post]=change_visibility_at,comment_count,commenter_count,' +
		'content,content_json_string,current_user_can_comment,' +
		'current_user_can_delete,current_user_can_view,' +
		'current_user_has_liked,embed,image,insights_last_updated_at,' +
		'is_paid,like_count,meta_image_url,min_cents_pledged_to_view,' +
		'post_file,post_metadata,published_at,patreon_url,post_type,' +
		'pledge_url,preview_asset_type,thumbnail,thumbnail_url,' +
		'teaser_text,title,upgrade_url,url,was_posted_by_campaign_owner,' +
		'has_ti_violation,moderation_status,' +
		'post_level_suspension_removal_date,pls_one_liners_by_category,' +
		'video_preview,view_count' + '&fields[post_tag]=tag_type,value' +
		'&fields[user]=image_url,full_name,url' +
		'&fields[access_rule]=access_rule_type,amount_cents' +
		'&fields[media]=id,image_urls,download_url,metadata,file_name' +
		'&fields[native_video_insights]=average_view_duration,' +
		'average_view_pct,has_preview,id,last_updated_at,num_views,' +
		'preview_views,video_duration' + '&page[cursor]=${x.init_cursor()}' + '${query}${order}' +
		'&json-api-version=1.0'
}

fn (x &Patreon) order(sort string) string {
	order := x.config('order-posts')
	if order.truthy() {
		return '&sort=' + match order.str() {
			'd', 'desc' { '-published_at' }
			'a', 'asc', 'r', 'reverse' { 'published_at' }
			else { order.str() }
		}
	}
	return if sort != '' { '&sort=' + sort } else { '' }
}

// build_file_generators returns the names of the generators.
fn build_file_generators(filetypes Value) ![]string {
	if filetypes.is_none() {
		return ['images', 'image_large', 'attachments', 'postfile', 'content']
	}
	types := if filetypes.is_str() { v(filetypes.s.split(',')) } else { filetypes }
	mut res := []string{}
	for ft in types.iter()! {
		if ft.str() !in ['images', 'image_large', 'attachments', 'postfile', 'content'] {
			return value.new_error('KeyError', ft.repr())
		}
		res << ft.str()
	}
	return res
}

fn (mut x Patreon) extract_bootstrap(page string) !Value {
	if data := x.next_bootstrap(page) {
		return data
	} else {
		x.log.debug('${exception.name(err)}: ${err.msg()}')
	}

	mut bootstrap := text.extr(page, 'window.patreon = {"bootstrap":', '},"apiServer"')
	if bootstrap != '' {
		return util.json_loads(bootstrap + '}')!
	}

	bootstrap = text.extr(page, 'window.patreon = wrapInProxy({"bootstrap":', '},"apiServer"')
	if bootstrap != '' {
		return util.json_loads(bootstrap + '}')!
	}

	bootstrap = text.extr(page, 'window.patreon.bootstrap,', '});')
	if bootstrap != '' {
		return util.json_loads(bootstrap + '}')!
	}

	data := text.extr(page, 'window.patreon = {', '};\n')
	if data != '' {
		if patreon := util.json_loads('{' + data + '}') {
			if patreon.has('bootstrap') {
				return patreon.get('bootstrap')
			}
		}
	}

	return exception.abort('Unable to extract bootstrap data')
}

fn (x &Patreon) next_bootstrap(page string) !Value {
	data := x.extract_nextdata(page)!
	env := data.at('props', 'pageProps', 'bootstrapEnvelope')!
	bootstrap := env.get('pageBootstrap')
	return if bootstrap.truthy() { bootstrap } else { env.at('bootstrap')! }
}

// PatreonCollection extracts a patreon collection.
struct PatreonCollection {
	Patreon
}

fn (mut x PatreonCollection) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		x.posts(emit)!
	})!
}

fn (mut x PatreonCollection) posts(emit Emit) ! {
	collection_id := x.group(0)
	collection := x.collection(collection_id)!
	x.kwdict.set('collection', collection)
	mut campaign_id := text.extr(collection.at('thumbnail', 'url')!.str(), '/campaign/', '/')

	if campaign_id == '' && collection.get('post_ids').truthy() {
		// On failure to extract campaign ID from thumbnail,
		// extract it from one of the posts in the collection
		post_id := collection.at('post_ids')!.idx(0)!
		data := x.request_json('${x.root}/api/posts/${post_id}?fields[post]=id')!
		campaign_id = data.at('data', 'relationships', 'campaign', 'data', 'id')!.str()
	}

	// patreon returns '400 Bad Request' without campaign_id filter
	url := x.build_url('posts', x.order('collection_order'), '&filter[campaign_id]=${campaign_id}' +
		'&filter[contains_exclusive_posts]=true' + '&filter[is_draft]=false' +
		'&filter[collection_id]=${collection_id}' + '&filter[include_drops]=true')
	x.pagination(url, emit)!
}

fn (x &PatreonCollection) order(sort string) string {
	order := x.config('order-posts')
	if order.truthy() {
		return '&sort=' + match order.str() {
			'a', 'asc' { 'collection_order' }
			// '-collection_order' results in a '400 Bad Request' error
			'd', 'desc', 'r', 'reverse' { '-published_at' }
			else { order.str() }
		}
	}
	return '&sort=' + sort
}

// PatreonPost extracts media from a single post.
struct PatreonPost {
	Patreon
}

fn (mut x PatreonPost) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		x.posts(emit)!
	})!
}

fn (mut x PatreonPost) posts(emit Emit) ! {
	url := x.build_url('/posts/' + x.group(0), '', '')
	post := x.request_json(url, notfound: x.cls.subcategory)!
	included := transform(post.at('included')!)!
	emit(x.process(post.at('data')!, included)!)!
}

// PatreonCreator extracts a creator's works.
struct PatreonCreator {
	Patreon
}

fn (mut x PatreonCreator) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		x.posts(emit)!
	})!
}

fn (mut x PatreonCreator) posts(emit Emit) ! {
	params := text.parse_query(x.group(1))
	campaign_id := x.get_campaign_id(params)!
	x.log.debug('campaign_id: ${campaign_id}')

	order := x.order(params.get_or('sort', '-published_at').str())
	url := x.build_url('posts', order, '&filter[campaign_id]=${campaign_id}' +
		'&filter[contains_exclusive_posts]=true' + '&filter[is_draft]=false' +
		'${get_filters(params)}')
	x.pagination(url, emit)!
}

fn (mut x PatreonCreator) get_campaign_id(params Value) !Value {
	creator := if x.has_group(0) { x.group(0) } else { 'None' }
	if creator.starts_with('id:') {
		return v(creator[3..])
	}

	campaign_id := params.get('c').or_(params.get('campaign_id'))
	if campaign_id.truthy() {
		return campaign_id
	}

	user_id := params.get('u')
	url := if user_id.truthy() { '${x.root}/user?u=${user_id}' } else { '${x.root}/${creator}' }
	page := x.request(url, notfound: x.cls.subcategory)!.text()

	mut data := value.none_
	if bootstrap := x.extract_bootstrap(page) {
		data = bootstrap
		if id := data.at('campaign', 'data', 'id') {
			return id
		} else {
			return x.no_campaign_id(data, err)
		}
	} else {
		if !exception.is_a(err, .control) {
			return x.no_campaign_id(data, err)
		}
	}

	// Next.js 13
	mut cid := text.extr(page, r'{\"value\":{\"campaign\":{\"data\":{\"id\":\"', r'\"')
	if cid != '' {
		return v(cid)
	}

	cid = text.extr(text.extr(page, '"contentUrl":', ','), '/campaign/', '/')
	if cid != '' {
		return v(cid)
	}

	cid = text.extr(page, r'\"id\":\"NavigationBar_', r'\"')
	if cid != '' {
		return v(cid)
	}

	return exception.abort('Failed to extract campaign ID')
}

fn (x &PatreonCreator) no_campaign_id(data Value, err IError) IError {
	if data.truthy() {
		x.log.debug(data.str())
	}
	return exception.abort('Unable to extract campaign ID (${exception.name(err)}: ${err.msg()})')
}

fn get_filters(params Value) string {
	mut res := ''
	for key, val in params.items() {
		if key.starts_with('filters[') {
			res += '&filter[${key[8..]}=${text.escape(val.str())}'
		}
	}
	return res
}

// PatreonUser extracts media from creators supported by you.
struct PatreonUser {
	Patreon
}

// skip_date is an error in upstream: its dt.from_ts() takes a timestamp, but the caller has a datetime.
fn (mut x PatreonUser) skip_date(date DateTime) !bool {
	return value.new_error('TypeError',
		"'datetime.datetime' object cannot be interpreted as an integer")
}

fn (mut x PatreonUser) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		x.posts(emit)!
	})!
}

fn (mut x PatreonUser) posts(emit Emit) ! {
	_, date_max := x.get_date_min_max(value.none_, value.none_)
	if date_max.truthy() {
		x.cursor = dt.from_ts(date_max.to_int()!.int())!.isoformat('T')
		x.start = x.cursor
	}

	url := x.build_url('stream', x.order(''), '&filter[is_following]=true' +
		'&json-api-use-default-includes=false')
	x.pagination(url, emit)!
}
