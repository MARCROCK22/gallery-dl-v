// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tungsten.run/
module tungsten

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?tungsten\.run'

// site is what the classes have in common.
const site = Class{
	category:      'tungsten'
	directory_fmt: ['{category}', '{user[username]}']
	filename_fmt:  '{date} {title:?/ /}{uuid}.{extension}'
	archive_fmt:   '{uuid}'
	root:          'https://tungsten.run'
}

pub const classes = [
	Class{
		...site
		name:        'TungstenPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/post/(\w+)'
		example:     'https://tungsten.run/post/AbCdEfGhIjKlMnOp'
		new:         fn () Site {
			return &TungstenPost{}
		}
	},
	Class{
		...site
		name:        'TungstenModelExtractor'
		subcategory: 'model'
		pattern:     base_pattern + r'/model/(\w+)(?:/?\?model_version=(\w+))?'
		example:     'https://tungsten.run/model/AbCdEfGhIjKlM'
		new:         fn () Site {
			return &TungstenModel{}
		}
	},
	Class{
		...site
		name:        'TungstenUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/user/([^/?#]+)(?:/posts)?/?(?:\?([^#]+))?'
		example:     'https://tungsten.run/user/USER'
		new:         fn () Site {
			return &TungstenUser{}
		}
	},
]

// Tungsten is the base of the tungsten extractors.
struct Tungsten {
	extractor.Extractor
}

// TungstenSite is a site whose items() is post_items().
interface TungstenSite {
	Site
mut:
	// posts emits the relevant posts.
	posts(emit Emit) !
}

// post_items is upstream's TungstenExtractor.items().
fn post_items(mut s TungstenSite) ! {
	mut x := s.base()
	s.posts(fn [mut x] (post Value) ! {
		url := post.at('original_url')!.as_str('rfind')!
		post.set('date', dt.parse_iso(post.at('created_at')!))
		post.set('filename', url.all_after_last('/'))
		post.set('extension', 'webp')
		x.yield_directory(post)!
		x.yield_url(url, post)!
	})!
}

fn (mut x Tungsten) pagination(url string, params Value, emit Emit) ! {
	per_page := 40
	mut pnum := 1
	params.set('page', pnum)
	params.set('per_page', per_page)

	headers := {
		'Origin':         x.root
		'Sec-Fetch-Dest': 'empty'
		'Sec-Fetch-Mode': 'cors'
		'Sec-Fetch-Site': 'same-site'
	}

	for {
		data := x.request_json(url, params: params, headers: headers)!

		for post in data.iter()! {
			emit(post)!
		}

		if data.len() < per_page {
			break
		}
		pnum++
		params.set('page', pnum)
	}
}

struct TungstenPost {
	Tungsten
}

fn (mut x TungstenPost) items() ! {
	post_items(mut x)!
}

fn (mut x TungstenPost) posts(emit Emit) ! {
	url := '${x.root}/post/${x.group(0)}'
	page := x.request(url)!.text()
	data := x.extract_nextdata(page)!
	emit(data.at('props', 'pageProps', 'post')!)!
}

struct TungstenModel {
	Tungsten
}

fn (mut x TungstenModel) items() ! {
	post_items(mut x)!
}

fn (mut x TungstenModel) posts(emit Emit) ! {
	uuid_model := x.group(0)
	mut uuid_version := x.group(1)

	if !x.has_group(1) {
		url := '${x.root}/model/${uuid_model}/'
		page := x.request(url)!.text()
		uuid_version = text.extr(page, '"modelVersionUUID":"', '"')
	}

	url := 'https://api.tungsten.run/v1/posts'
	params := v({
		'sort':               'top_all_time'
		'tweakable_only':     'false'
		'following':          'false'
		'model_version_uuid': uuid_version
	})
	x.pagination(url, params, emit)!
}

struct TungstenUser {
	Tungsten
}

fn (mut x TungstenUser) items() ! {
	post_items(mut x)!
}

fn (mut x TungstenUser) posts(emit Emit) ! {
	user, qs := x.group(0), x.group(1)
	page := x.request('${x.root}/user/${user}')!.text()
	uuid_user := text.extr(page, '"user":{"uuid":"', '"')

	url := 'https://api.tungsten.run/v1/users/${uuid_user}/posts'
	params := text.parse_query(qs)
	params.setdefault('sort', 'top_all_time')
	x.kwdict.set('search_tags', params.get_or('tag', ''))
	x.pagination(url, params, emit)!
}
