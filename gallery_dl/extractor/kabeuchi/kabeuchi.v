// Copyright 2020-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://kabe-uchiroom.com/
module kabeuchi

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		name:          'KabeuchiUserExtractor'
		category:      'kabeuchi'
		subcategory:   'user'
		directory_fmt: ['{category}', '{twitter_user_id} {twitter_id}']
		filename_fmt:  '{id}_{num:>02}{title:?_//}.{extension}'
		archive_fmt:   '{id}_{num}'
		root:          'https://kabe-uchiroom.com'
		pattern:       r'(?:https?://)?kabe-uchiroom\.com/mypage/?\?id=(\d+)'
		example:       'https://kabe-uchiroom.com/mypage/?id=12345'
		new:           fn () Site {
			return &KabeuchiUser{}
		}
	},
]

const keys = ['image1', 'image2', 'image3', 'image4', 'image5', 'image6']

struct KabeuchiUser {
	extractor.Extractor
}

fn (mut x KabeuchiUser) items() ! {
	uid := x.group(0)
	base := '${x.root}/accounts/upfile/${value.slice(uid, -1)}/${uid}/'

	x.posts(uid, fn [mut x, base] (post Value) ! {
		if post.get('is_ad').truthy() || !post.at('image1')!.truthy() {
			return
		}

		post.set('date', dt.parse_iso(post.at('created_at')!))
		x.yield_directory(post)!

		for i, key in keys {
			name := post.at(key)!
			if !name.truthy() {
				break
			}
			url := base + name.str()
			num := i + 1
			post.set('num', num)
			x.yield_url(url, text.nameext_from_url(name.str(), post))!
		}
	})!
}

fn (mut x KabeuchiUser) posts(uid string, emit Emit) ! {
	url := '${x.root}/mypage/?id=${uid}'
	response := x.request(url)!
	if response.history.len > 0 && response.url == x.root + '/' {
		return exception.not_found('user')
	}
	target_id := text.extr(response.text(), 'user_friend_id = "', '"')
	x.pagination(target_id, emit)!
}

fn (mut x KabeuchiUser) pagination(target_id string, emit Emit) ! {
	url := x.root + '/get_posts.php'
	data := value.dict({
		'user_id':     v('0')
		'target_id':   v(target_id)
		'type':        v('uploads')
		'sort_type':   v('0')
		'category_id': v('all')
		'latest_post': v('')
		'page_num':    v(0)
	})

	for {
		info := x.request_json(url, method: 'POST', data: data)!
		datas := info.at('datas')!

		if !datas.truthy() || !datas.is_list() {
			return
		}
		for post in datas.arr() {
			emit(post)!
		}

		last_id := datas.idx(-1)!.at('id')!
		if last_id == info.at('last_data')! {
			return
		}
		data.set('latest_post', last_id)
		data.set('page_num', data.at('page_num')!.int() + 1)
	}
}
