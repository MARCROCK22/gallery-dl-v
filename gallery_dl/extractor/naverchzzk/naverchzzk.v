// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://chzzk.naver.com/
module naverchzzk

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category:      'naver-chzzk'
	directory_fmt: ['{category}', '{user[userNickname]}']
	filename_fmt:  '{uid}_{id}_{num}.{extension}'
	archive_fmt:   '{uid}_{id}_{num}'
}

pub const classes = [
	Class{
		...site
		name:        'NaverChzzkCommentExtractor'
		subcategory: 'comment'
		pattern:     r'(?:https?://)?chzzk\.naver\.com/(\w+)/community/detail/(\d+)'
		example:     'https://chzzk.naver.com/0123456789abcdef/community/detail/12345'
		new:         fn () Site {
			return &Comment{}
		}
	},
	Class{
		...site
		name:             'NaverChzzkCommunityExtractor'
		subcategory:      'community'
		request_interval: '0.5-1.5'
		pattern:          r'(?:https?://)?chzzk\.naver\.com/(\w+)/community'
		example:          'https://chzzk.naver.com/0123456789abcdef/community'
		new:              fn () Site {
			return &Community{}
		}
	},
]

// Chzzk is the base of the chzzk.naver.com extractors.
struct Chzzk {
	extractor.Extractor
}

fn (mut x Chzzk) request_api(uid string, id string, params Value) !Value {
	return x.request_json('https://apis.naver.com/nng_main/nng_comment_api/v1/type/CHANNEL_POST/id/${uid}/comments/${id}',
		params: params
	)!.at('content')!
}

// comment_items sends the files of a comment: the loop of upstream's items().
fn (mut x Chzzk) comment_items(comment Value) ! {
	data := comment.at('comment')!
	attaches := data.at('attaches')!
	data.delete('attaches')
	files := if attaches.truthy() { attaches.iter()! } else { []Value{} }
	data.set('id', data.at('commentId')!)
	data.set('uid', data.at('objectId')!)
	data.set('user', comment.at('user')!)
	data.set('count', files.len)
	data.set('date', dt.parse(data.at('createdDate')!, '%Y%m%d%H%M%S'))

	x.yield_directory(data)!
	for i, file in files {
		data.set('num', i + 1)
		extra := file.get('extraJson')
		if extra.truthy() {
			file.update(value.json_loads(extra.str())!)
		}
		file.set('date', dt.parse_iso(file.at('createdDate')!))
		file.set('date_updated', dt.parse_iso(file.at('updatedDate')!))
		data.set('file', file)
		url := file.at('attachValue')!.str()
		x.yield_url(url, text.nameext_from_url(url, data))!
	}
}

// Comment is for individual comment from chzzk.naver.com
struct Comment {
	Chzzk
}

fn (mut x Comment) items() ! {
	res := x.request_api(x.group(0), x.group(1), value.none_)!
	x.comment_items(value.dict({
		'comment': res.at('comment')!
		'user':    res.at('user')!
	}))!
}

// Community is for comments from chzzk.naver.com
struct Community {
	Chzzk
}

fn (mut x Community) items() ! {
	x.comments(fn [mut x] (comment Value) ! {
		x.comment_items(comment)!
	})!
}

fn (mut x Community) comments(emit Emit) ! {
	uid := x.group(0)
	limit := 10
	mut offset := text.parse_int(x.config('offset'))
	for {
		comments := x.request_api(uid, '', value.dict({
			'limit':      v(limit)
			'offset':     v(offset)
			'pagingType': v('PAGE')
		}))!.at('comments')!
		for comment in comments.at('data')!.iter()! {
			emit(comment)!
		}
		if !comments.at('page', 'next')!.truthy() {
			return
		}
		offset += limit
	}
}
