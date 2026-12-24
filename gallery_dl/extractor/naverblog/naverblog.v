// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://blog.naver.com/
module naverblog

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.value { DateTime, Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category: 'naver-blog'
	root:     'https://blog.naver.com'
}

pub const classes = [
	Class{
		...site
		name:          'NaverBlogPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{blog[user]} {blog[id]}', '{post[date]:%Y-%m-%d} {post[title]}']
		filename_fmt:  '{num:>03}.{extension}'
		archive_fmt:   '{blog[id]}_{post[num]}_{num}'
		pattern:       r'(?:https?://)?blog\.naver\.com/(?:PostView\.n(?:aver|hn)\?blogId=(\w+)&logNo=(\d+)|(\w+)/(\d+)/?$)'
		example:       'https://blog.naver.com/BLOGID/12345'
		new:           fn () Site {
			return &Post{}
		}
	},
	Class{
		...site
		name:             'NaverBlogBlogExtractor'
		subcategory:      'blog'
		categorytransfer: true
		pattern:          r'(?:https?://)?blog\.naver\.com/(?:PostList\.n(?:aver|hn)\?(?:[^&#]+&)*blogId=([^&#]+)|(\w+)/?$)'
		example:          'https://blog.naver.com/BLOGID'
		new:              fn () Site {
			return &Blog{}
		}
	},
]

// Post is for blog posts on blog.naver.com
struct Post {
	extractor.GalleryExtractor
mut:
	blog_id string
	post_id string
}

fn (mut x Post) setup() ! {
	if x.group(0) != '' {
		x.blog_id = x.group(0)
		x.post_id = x.group(1)
	} else {
		x.blog_id = x.group(2)
		x.post_id = x.group(3)
	}

	x.page_url = '${x.root}/PostView.nhn?blogId=${x.blog_id}&logNo=${x.post_id}'
}

fn (mut x Post) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Post) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	post := value.dict({
		'title':       v(text.unescape(extr.get('"og:title" content="', '"')))
		'description': v(text.unescape(extr.get('"og:description" content="', '"')).replace('&nbsp;',
			' '))
		'num':         v(text.parse_int(x.post_id))
	})
	blog := value.dict({
		'id':   v(x.blog_id)
		'num':  v(text.parse_int(extr.get("var blogNo = '", "'")))
		'user': v(extr.get("var nickName = '", "'"))
	})

	mut date := extr.get('se_publishDate pcol2">', '<')
	if date == '' {
		date = extr.get('_postAddDate">', '<')
	}
	post.set('date', parse_datetime(date)!)

	return value.dict({
		'post': post
		'blog': blog
	})
}

fn parse_datetime(dt_string string) !DateTime {
	if dt_string.contains('전') {
		ts := dt.now()
		return dt.datetime(ts.year, ts.month, ts.day)!
	}
	return dt.parse(dt_string, '%Y. %m. %d. %H:%M')
}

fn (mut x Post) images(page string, emit Emit) ! {
	x.extract_images(page, emit)!
	if x.config('videos', v(true)).truthy() {
		x.extract_videos(page, emit)!
	}
}

fn (mut x Post) extract_images(page string, emit Emit) ! {
	for src in text.extract_iter(page, 'data-lazy-src="', '"') {
		mut url := src.replace_once('://post', '://blog').all_before('?')
		if text.unquote(url).contains('\ufffd') {
			url = unquote_euc_kr(url)
		}
		emit(extractor.image(url))!
	}
}

// unquote_euc_kr is text.unquote(url, encoding="EUC-KR").
fn unquote_euc_kr(url string) string {
	mut out := ''
	mut start := 0
	for start < url.len {
		// only the ASCII characters are bytes in this encoding
		ascii := url[start] < 0x80
		mut end := start + 1
		for end < url.len && (url[end] < 0x80) == ascii {
			end++
		}
		part := url[start..end]
		out += if ascii {
			decoded, _ := http.decode_text(text.unquote_bytes(part), 'euc_kr') or { part, false }
			decoded
		} else {
			part
		}
		start = end
	}
	return out
}

fn (mut x Post) extract_videos(page string, emit Emit) ! {
	mut media := ?Value(none)
	for module_ in text.extract_iter(page, " data-module='", "'") {
		if !module_.contains('"v2_video"') {
			continue
		}
		data := module_data(module_) or {
			x.video_warning(media, err)!
			continue
		}
		media = data
		video := x.extract_media(data) or {
			x.video_warning(media, err)!
			continue
		}
		emit(video)!
	}
}

fn module_data(module_ string) !Value {
	return value.json_loads(module_)!.at('data')!
}

// video_warning is the `except` of upstream. When a module has no data, `media` is still that of the
// module before.
fn (mut x Post) video_warning(media ?Value, exc IError) ! {
	data := media or {
		return value.new_error('UnboundLocalError', "local variable 'media' referenced before assignment")
	}
	if !data.is_dict() {
		return value.new_error('AttributeError', "'${data.type_name()}' object has no attribute 'get'")
	}
	x.log.warning("${x.post_id}: Failed to extract video '${data.get('vid')}' (${exception.name(exc)}: ${exc.msg()})")
}

fn (mut x Post) extract_media(media Value) !Value {
	url := 'https://apis.naver.com/rmcnmv/rmcnmv/vod/play/v2.0/' + media.at('vid')!.to_str()!
	params := value.dict({
		'key':         media.at('inkey')!
		'sid':         v('2')
		// 'pid': v('00000000-0000-0000-0000-000000000000')
		'nonce':       v(i64(dt.time()))
		'devt':        v('html5_pc')
		'prv':         v('N')
		'aup':         v('N')
		'stpb':        v('N')
		'cpl':         v('ko_KR')
		'providerEnv': v('real')
		'adt':         v('glad')
		'lc':          v('ko_KR')
	})
	data := x.request_json(url, params: params)!
	list := data.at('videos', 'list')!.iter()!
	if list.len == 0 {
		return value.new_error('ValueError', 'max() arg is an empty sequence')
	}
	mut video := list[0]
	mut largest := video.get('size').or_(v(0))
	for other in list[1..] {
		size := other.get('size').or_(v(0))
		order := size.compare(largest) or {
			return value.new_error('TypeError', err.msg().replace_once("'<'", "'>'"))
		}
		if order > 0 {
			video, largest = other, size
		}
	}
	return extractor.image(video.at('source')!.str(), video)
}

// Blog is for a user's blog on blog.naver.com
struct Blog {
	extractor.Extractor
mut:
	blog_id string
}

fn (mut x Blog) setup() ! {
	x.blog_id = if x.group(0) != '' { x.group(0) } else { x.group(1) }
}

fn (mut x Blog) items() ! {
	// fetch first post number
	mut url := '${x.root}/PostList.nhn?blogId=${x.blog_id}'
	post_num := text.extr(x.request(url)!.text(), 'gnFirstLogNo = "', '"')

	// setup params for API calls
	url = x.root + '/PostViewBottomTitleListAsync.nhn'
	params := value.dict({
		'blogId':              v(x.blog_id)
		'logNo':               v(if post_num != '' { post_num } else { '0' })
		'viewDate':            v('')
		'categoryNo':          v('')
		'parentCategoryNo':    v('')
		'showNextPage':        v('true')
		'showPreviousPage':    v('false')
		'sortDateInMilli':     v('')
		'isThumbnailViewType': v('false')
		'countPerPage':        v('')
	})

	// loop over all posts
	for {
		data := x.request_json(url, params: params)!

		for post in data.at('postList')!.iter()! {
			post_url := '${x.root}/PostView.nhn?blogId=${x.blog_id}&logNo=${post.at('logNo')!}'
			post.set('url', post_url)
			post.set('_extractor', 'NaverBlogPostExtractor')
			x.yield_queue(post_url, post)!
		}

		if !data.at('hasNextPage')!.truthy() {
			return
		}
		params.set('logNo', data.at('nextIndexLogNo')!)
		params.set('sortDateInMilli', data.at('nextIndexSortDate')!)
	}
}
