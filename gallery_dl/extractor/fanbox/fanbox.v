// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.fanbox.cc/
module fanbox

import math
import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Extractor, Message, Site }
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?fanbox\.cc'

// site is what the classes have in common.
const site = Class{
	category:      'fanbox'
	directory_fmt: ['{category}', '{creatorId}']
	filename_fmt:  '{id}_{num}.{extension}'
	archive_fmt:   '{id}_{num}'
	root:          'https://www.fanbox.cc'
	browser:       'firefox'
}

pub const classes = [
	Class{
		...site
		name:        'FanboxCreatorExtractor'
		subcategory: 'creator'
		pattern:     r'(?:https?://)?(?:(?!www\.)([\w-]+)\.fanbox\.cc|(?:www\.)?fanbox\.cc/@([\w-]+))(?:/posts)?/?(?:\?([^#]+))?$'
		example:     'https://USER.fanbox.cc/'
		new:         fn () Site {
			return &FanboxCreator{}
		}
	},
	Class{
		...site
		name:        'FanboxTagExtractor'
		subcategory: 'tag'
		pattern:     r'(?:https?://)?(?:(?!www\.)([\w-]+)\.fanbox\.cc|(?:www\.)?fanbox\.cc/@([\w-]+))/tags/([^/?#]+)'
		example:     'https://USER.fanbox.cc/tags/TAG'
		new:         fn () Site {
			return &FanboxTag{}
		}
	},
	Class{
		...site
		name:        'FanboxPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?(?:(?!www\.)([\w-]+)\.fanbox\.cc|(?:www\.)?fanbox\.cc/@([\w-]+))/posts/(\d+)'
		example:     'https://USER.fanbox.cc/posts/12345'
		new:         fn () Site {
			return &FanboxPost{}
		}
	},
	Class{
		...site
		name:        'FanboxHomeExtractor'
		subcategory: 'home'
		pattern:     base_pattern + '/?\$'
		example:     'https://fanbox.cc/'
		new:         fn () Site {
			return &FanboxHome{}
		}
	},
	Class{
		...site
		name:        'FanboxSupportingExtractor'
		subcategory: 'supporting'
		pattern:     base_pattern + '/home/supporting'
		example:     'https://fanbox.cc/home/supporting'
		new:         fn () Site {
			return &FanboxSupporting{}
		}
	},
	Class{
		name:        'FanboxRedirectExtractor'
		category:    'fanbox'
		subcategory: 'redirect'
		no_cookies:  true
		pattern:     r'(?:https?://)?(?:www\.)?pixiv\.net/fanbox/creator/(\d+)'
		example:     'https://www.pixiv.net/fanbox/creator/12345'
		new:         fn () Site {
			return &FanboxRedirect{}
		}
	},
]

// State is what upstream keeps in the class FanboxExtractor itself.
@[heap]
struct State {
mut:
	warning bool = true
}

const state_ = &State{}

fn state() &State {
	return unsafe { state_ }
}

struct Fanbox {
	Extractor
mut:
	headers       http.Headers
	embeds        Value
	fee_min       Value
	fee_max       Value
	fee_checked   bool // for upstream's `self._check_fee = util.false`
	meta_user     bool
	meta_plan     bool
	meta_comments bool
}

fn (mut x Fanbox) init() ! {
	x.headers = http.new_headers({
		'Accept': 'application/json, text/plain, */*'
	})
	x.headers.set_none('Cookie')
	x.embeds = x.config('embeds', v(true))
	x.fee_min = x.config('fee-min')
	x.fee_max = x.config('fee-max')

	mut includes := x.config('metadata')
	if includes.truthy() {
		if includes.is_str() {
			includes = v(includes.s.split(','))
		} else if !includes.is_list() {
			includes = v(['user', 'plan'])
		}
		x.meta_user = includes.contains('user')
		x.meta_plan = includes.contains('plan')
		x.meta_comments = includes.contains('comments')
	}

	if x.config('comments').truthy() {
		x.meta_comments = true
	}

	mut s := state()
	if s.warning {
		if !x.cookies_check(['FANBOXSESSID']) {
			x.log.warning("no 'FANBOXSESSID' cookie set")
		}
		s.warning = false
	}
}

// post_items is items() with the posts() of a class.
fn (mut x Fanbox) post_items(posts fn (Emit) !) ! {
	posts(fn [mut x] (post Value) ! {
		mut item := post
		if x.check_fee(item)! {
			item = x.request_post(item)!
		}
		content_body := x.extract_post(item)!
		x.yield_directory(item)!
		x.get_urls_from_post(content_body, item)!
	})!
}

fn (mut x Fanbox) pagination(first string, emit Emit) ! {
	mut url := first
	for url != '' {
		url = text.ensure_http_scheme(url)
		body := x.request_json(url, headers: x.headers)!.at('body')!

		for item in body.at('items')!.iter()! {
			emit(item)!
		}

		url = body.at('nextUrl')!.or_(v('')).str()
	}
}

fn (mut x Fanbox) check_fee(item Value) !bool {
	if x.fee_checked {
		return false
	}
	if !x.fee_min.is_none() && x.fee_min.compare(item.at('feeRequired')!)! > 0 {
		x.log.warning('Skipping post ${item.at('id')!} (feeRequired of ${item.at('feeRequired')!} < ${x.fee_min})')
	} else if !x.fee_max.is_none() && x.fee_max.compare(item.at('feeRequired')!)! < 0 {
		x.log.warning('Skipping post ${item.at('id')!} (feeRequired of ${item.at('feeRequired')!} > ${x.fee_max})')
	} else {
		return true
	}
	return false
}

fn (mut x Fanbox) request_post(item Value) !Value {
	return x.post_info(item) or {
		failure := err
		x.log.warning('Skipping post ${item.at('id')!} (${exception.name(failure)}: ${failure.msg()})')
		return item
	}
}

fn (mut x Fanbox) post_info(item Value) !Value {
	url := 'https://api.fanbox.cc/post.info?postId=' + item.at('id')!.to_str()!
	return x.request_json(url, headers: x.headers)!.at('body', 'post')!
}

// extract_post fetches and processes post data. It returns the content of the post, which `post` does
// not have anymore.
fn (mut x Fanbox) extract_post(post Value) !Value {
	if !post.is_dict() {
		return value.new_error('TypeError',
			"'${post.type_name()}' object does not support item assignment")
	}
	post.set('archives', value.tuple([]))

	content_body := post.pop('body')
	if content_body.truthy() {
		if content_body.has('html') {
			post.set('html', content_body.get('html'))
		}
		if post.at('type')! == v('article') {
			post.set('articleBody', content_body.copy())
		}
		if content_body.has('blocks') {
			mut content := []Value{} // text content
			mut images := []Value{} // image IDs in 'body' order
			mut files := []Value{} // file IDs in 'body' order

			for block in content_body.at('blocks')!.iter()! {
				if block.has('text') {
					content << block.get('text')
				}
				if block.has('links') {
					for link in block.get('links').iter()! {
						content << link.at('url')!
					}
				}
				if block.has('imageId') {
					images << block.get('imageId')
				}
				if block.has('fileId') {
					files << block.get('fileId')
				}
			}

			post.set('content', join_lines(content)!)

			sort_map(content_body, 'imageMap', images)
			file_map := sort_map(content_body, 'fileMap', files)
			if file_map.truthy() {
				archives := new_list()
				for file in file_map.values() {
					extension := file.get_or('extension', '').as_str('lower')!
					if text.lower(extension) in util.exts_archive {
						archives.push(file)
					}
				}
				post.set('archives', archives)
			}
		}
	}

	post.set('date', if post.has('publishedDatetime') {
		v(dt.parse_iso(post.get('publishedDatetime')))
	} else {
		value.none_
	})
	post.set('text', content_body.get('text'))
	post.set('isCoverImage', false)

	cid := post.get('creatorId')
	if x.meta_user && !cid.is_none() {
		post.set('user', x.cache('fanbox._get_user_data-${cid}', fn [mut x, cid] () !Value {
			return x.get_user_data(cid)!
		})!)
	}
	if x.meta_plan && !cid.is_none() {
		plans := x.cache('fanbox._get_plan_data-${cid}', fn [mut x, cid] () !Value {
			return x.get_plan_data(cid)!
		})!
		fee := post.get('feeRequired').or_(v(0))
		if !plans.contains(fee) {
			mut fees := plans.key_values().map(it.int()).filter(it >= fee.int())
			fees.sort()
			mut plan := value.none_
			if fees.len > 0 {
				plan = plans.idx(int(fees[0]))!
			} else {
				plan = plans.idx(0)!.copy()
				plan.set('fee', fee)
			}
			plans.set_key(fee, plan)!
		}
		post.set('plan', plans.idx(int(fee.int()))!)
	}
	if x.meta_comments {
		if post.get('commentCount').truthy() {
			post.set('comments', x.get_comment_data(post.at('id')!.to_str()!))
		} else {
			post.set('comments', value.tuple([]))
		}
	}

	return content_body
}

// join_lines is `"\n".join(content)`.
fn join_lines(content []Value) !string {
	for i, line in content {
		if !line.is_str() {
			return value.new_error('TypeError',
				'sequence item ${i}: expected str instance, ${line.type_name()} found')
		}
	}
	return content.map(it.s).join('\n')
}

fn sort_map(body Value, key string, ids []Value) Value {
	orig := body.get(key)
	if !orig.truthy() {
		return orig
	}

	new := new_dict()
	for id in ids {
		if orig.has(id.str()) {
			new.set(id.str(), orig.get(id.str()))
		}
	}
	body.set(key, new)

	return new
}

fn (mut x Fanbox) get_user_data(creator_id Value) !Value {
	url := 'https://api.fanbox.cc/creator.get'
	params := value.dict({
		'creatorId': creator_id
	})
	data := x.request_json(url, params: params, headers: x.headers)!

	user := data.at('body')!
	inner := user.at('user')!
	user.delete('user')
	user.update(inner)

	return user
}

fn (mut x Fanbox) get_plan_data(creator_id Value) !Value {
	url := 'https://api.fanbox.cc/plan.listCreator'
	params := value.dict({
		'creatorId': creator_id
	})
	data := x.request_json(url, params: params, headers: x.headers)!

	plans := new_dict()
	plans.set_key(v(0), value.dict({
		'id':              v('')
		'title':           v('')
		'fee':             v(0)
		'description':     v('')
		'coverImageUrl':   v('')
		'creatorId':       creator_id
		'hasAdultContent': value.none_
		'paymentMethod':   value.none_
	}))!
	for plan in data.at('body', 'plans')!.iter()! {
		plan.at('user')!
		plan.delete('user')
		plans.set_key(plan.at('fee')!, plan)!
	}

	return plans
}

fn (mut x Fanbox) get_comment_data(post_id string) Value {
	url := 'https://api.fanbox.cc/post.getComments?limit=10&postId=' + post_id

	comments := new_list()
	x.collect_comments(url, comments) or {
		x.log.debug('comments: ${exception.name(err)}: ${err.msg()}')
	}
	return comments
}

fn (mut x Fanbox) collect_comments(first string, comments Value) ! {
	mut url := first
	for url != '' {
		comlist := x.request_json(text.ensure_http_scheme(url), headers: x.headers)!.at('body',
			'commentList')!
		comments.extend(v(comlist.at('items')!.iter()!))
		url = comlist.at('nextUrl')!.or_(v('')).str()
	}
}

fn (mut x Fanbox) get_urls_from_post(content_body Value, post Value) ! {
	mut num := 0
	mut cover_image := post.get('coverImageUrl').or_(v('')).str()
	if cover_image != '' {
		cover_image = re.re('/c/[0-9a-z_]+').sub('', cover_image)
		final_post := post.copy()
		final_post.set('isCoverImage', true)
		final_post.set('fileUrl', cover_image)
		text.nameext_from_url(cover_image, final_post)
		final_post.set('num', num)
		num++
		x.yield_url(cover_image, final_post)!
	}

	if !content_body.truthy() {
		return
	}

	if content_body.has('html') {
		mut html_urls := []string{}
		html := content_body.get('html')
		page := if html.is_str() { html.s } else { '' }

		for href in text.extract_iter(page, 'href="', '"') {
			if href.contains('fanbox.pixiv.net/images/entry') {
				html_urls << href
			} else if href.contains('downloads.fanbox.cc') {
				html_urls << href
			}
		}
		for src in text.extract_iter(page, 'data-src-original="', '"') {
			html_urls << src
		}

		for url in html_urls {
			final_post := post.copy()
			text.nameext_from_url(url, final_post)
			final_post.set('fileUrl', url)
			final_post.set('num', num)
			num++
			x.yield_url(url, final_post)!
		}
	}

	for group in ['images', 'imageMap'] {
		if content_body.has(group) {
			// imageMap is a dict with image objects as values
			for item in objects(content_body.get(group))! {
				url := item.at('originalUrl')!.str()
				final_post := post.copy()
				final_post.set('fileUrl', url)
				text.nameext_from_url(url, final_post)
				if item.has('extension') {
					final_post.set('extension', item.get('extension'))
				}
				final_post.set('fileId', item.get('id'))
				final_post.set('width', item.get('width'))
				final_post.set('height', item.get('height'))
				final_post.set('num', num)
				num++
				x.yield_url(url, final_post)!
			}
		}
	}

	for group in ['files', 'fileMap'] {
		if content_body.has(group) {
			// fileMap is a dict with file objects as values
			for item in objects(content_body.get(group))! {
				url := item.at('url')!.str()
				final_post := post.copy()
				final_post.set('fileUrl', url)
				text.nameext_from_url(url, final_post)
				if item.has('extension') {
					final_post.set('extension', item.get('extension'))
				}
				if item.has('name') {
					final_post.set('filename', item.get('name'))
				}
				final_post.set('fileId', item.get('id'))
				final_post.set('num', num)
				num++
				x.yield_url(url, final_post)!
			}
		}
	}

	if x.embeds.truthy() {
		mut embeds_found := []Value{}
		if content_body.has('video') {
			embeds_found << content_body.get('video')
		}
		embed_map := content_body.get_or('embedMap', new_dict())
		if !embed_map.is_dict() {
			return value.new_error('AttributeError',
				"'${embed_map.type_name()}' object has no attribute 'values'")
		}
		embeds_found << embed_map.values()

		for embed in embeds_found {
			msg_type, url, final_post := x.process_embed(post, embed)!
			if url == '' {
				continue
			}
			final_post.set('num', num)
			num++
			if msg_type == .url {
				x.yield_url(url, final_post)!
			} else {
				x.yield_queue(url, final_post)!
			}
		}
	}
}

// objects are the elements of a list, or the values of a dict.
fn objects(group Value) ![]Value {
	return if group.is_dict() { group.values() } else { group.iter()! }
}

// process_embed returns the parts of a message. The URL is '' where upstream returns None.
fn (mut x Fanbox) process_embed(post Value, embed Value) !(Message, string, Value) {
	final_post := post.copy()
	provider := embed.at('serviceProvider')!.str()
	content_id := embed.get('videoId').or_(embed.get('contentId'))
	ytdl := x.embeds == v('ytdl')
	prefix := if ytdl { 'ytdl:' } else { '' }
	mut url := ''
	mut is_video := false

	match provider {
		'soundcloud' {
			url = prefix + 'https://soundcloud.com/' + content_id.to_str()!
			is_video = true
		}
		'youtube' {
			url = prefix + 'https://youtube.com/watch?v=' + content_id.to_str()!
			is_video = true
		}
		'vimeo' {
			url = prefix + 'https://vimeo.com/' + content_id.to_str()!
			is_video = true
		}
		'fanbox' {
			// this is an old URL format that redirects
			// to a proper Fanbox URL
			url = 'https://www.pixiv.net/fanbox/' + content_id.to_str()!
			// resolve redirect
			if location := x.request_location(url) {
				url = location
				final_post.set('_extractor', 'FanboxPostExtractor')
			} else {
				url = ''
				x.log.warning('Unable to extract fanbox embed ${content_id} (${exception.name(err)}: ${err.msg()})')
			}
		}
		'twitter' {
			url = 'https://twitter.com/_/status/' + content_id.to_str()!
		}
		'google_forms' {
			url = 'https://docs.google.com/forms/d/e/${content_id}/viewform?usp=sf_link'
		}
		else {
			x.log.warning('service not recognized: ${provider}')
		}
	}

	mut msg_type := Message.queue
	if url != '' {
		final_post.set('embed', embed)
		final_post.set('embedUrl', url)
		text.nameext_from_url(url, final_post)
		if is_video && ytdl {
			msg_type = .url
		}
	}
	return msg_type, url, final_post
}

// FanboxCreator extracts a pixivFANBOX creator's works.
struct FanboxCreator {
	Fanbox
mut:
	offset int
}

fn (mut x FanboxCreator) skip_posts(num int) !int {
	x.offset += num
	return num
}

fn (mut x FanboxCreator) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		x.posts(emit)!
	})!
}

fn (mut x FanboxCreator) posts(emit Emit) ! {
	params := text.parse_query(x.group(2))
	if params.has('page') {
		x.offset += int(text.parse_int(params.get('page'))) * 10
	} else {
		offset := x.config('offset')
		if offset.truthy() {
			x.offset += int(offset.to_int()!.int())
		}
	}

	url := 'https://api.fanbox.cc/post.paginateCreator?creatorId='
	creator_id := if x.group(0) != '' { x.group(0) } else { x.group(1) }
	x.pagination_creator(url + creator_id, emit)!
}

fn (mut x FanboxCreator) pagination_creator(first string, emit Emit) ! {
	mut urls := x.request_json(first, headers: x.headers)!.at('body', 'pageUrls')!.iter()!
	mut remainder := 0
	if x.offset != 0 {
		quotient := int(math.floor(f64(x.offset) / 10))
		remainder = x.offset - quotient * 10
		if quotient != 0 {
			urls = urls#[quotient..].clone()
		}
	}

	for page in urls {
		url := text.ensure_http_scheme(page.str())
		mut posts := x.request_json(url, headers: x.headers)!.at('body', 'posts')!.iter()!
		if remainder != 0 {
			posts = posts#[remainder..].clone()
			remainder = 0
		}
		for post in posts {
			emit(post)!
		}
	}
}

// FanboxTag extracts a pixivFANBOX creator's tagged works.
struct FanboxTag {
	Fanbox
}

fn (mut x FanboxTag) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		x.posts(emit)!
	})!
}

fn (mut x FanboxTag) posts(emit Emit) ! {
	cid := if x.group(0) != '' { x.group(0) } else { x.group(1) }
	tag := x.group(2)
	x.kwdict.set('search_tags', text.unquote(tag))
	url := 'https://api.fanbox.cc/post.listTagged?creatorId=${cid}&tag=${tag}'
	x.pagination(url, emit)!
}

// FanboxPost extracts media from a single pixivFANBOX post.
struct FanboxPost {
	Fanbox
}

fn (mut x FanboxPost) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		x.posts(emit)!
	})!
}

fn (mut x FanboxPost) posts(emit Emit) ! {
	item := value.dict({
		'id':          v(x.group(2))
		'feeRequired': v(0)
	})
	mut post := x.request_post(item)!
	if !x.check_fee(post)! {
		post = item
	}
	x.fee_checked = true
	emit(post)!
}

// FanboxHome extracts your pixivFANBOX home feed.
struct FanboxHome {
	Fanbox
}

fn (mut x FanboxHome) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		x.pagination('https://api.fanbox.cc/post.listHome?limit=10', emit)!
	})!
}

// FanboxSupporting extracts your supported pixivFANBOX users feed.
struct FanboxSupporting {
	Fanbox
}

fn (mut x FanboxSupporting) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		x.pagination('https://api.fanbox.cc/post.listSupporting?limit=10', emit)!
	})!
}

// FanboxRedirect follows pixiv redirects to fanbox.cc.
struct FanboxRedirect {
	Extractor
}

fn (mut x FanboxRedirect) items() ! {
	url := 'https://www.pixiv.net/fanbox/creator/' + x.group(0)
	location := x.request_location(url, notfound: 'user')!
	x.yield_queue(location, value.dict({
		'_extractor': v('FanboxCreatorExtractor')
	}))!
}
