// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cara.app/
module cara

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?cara\.app'

// site is what the classes have in common.
const site = Class{
	category:      'cara'
	directory_fmt: ['{category}', '{name} ({authorId})']
	filename_fmt:  '{date}{title:? //} {num:>02} ({id}).{extension}'
	archive_fmt:   '{file_id}'
	root:          'https://cara.app'
}

pub const classes = [
	Class{
		...site
		name:        'CaraPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + '/post/([0-9a-f-]{36})'
		example:     'https://cara.app/post/01234567-89ab-cdef-0123-456789abcdef'
		new:         fn () Site {
			return &CaraPost{}
		}
	},
	Class{
		...site
		name:        'CaraUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/([\w-]+)'
		example:     'https://cara.app/USER'
		new:         fn () Site {
			return &CaraUser{}
		}
	},
]

const root_cdn = 'https://cdn.cara.app'

// CaraSite is a site whose items() is post_items().
interface CaraSite {
	Site
mut:
	// posts emits the relevant posts.
	posts(emit Emit) !
}

// post_items is upstream's CaraExtractor.items().
fn post_items(mut s CaraSite) ! {
	mut x := s.base()

	s.posts(fn [mut x] (post Value) ! {
		imgs := images(post)!

		post.set('count', imgs.len)
		post.set('date', dt.parse_iso(post.at('createdAt')!))
		x.yield_directory(post)!

		for i, img in imgs {
			num := i + 1
			post.set('num', num)
			img.set('file_id', img.pop('id'))
			src := img.at('src')!.str()
			post.update(img)
			text.nameext_from_url(src, post)
			x.yield_url('${root_cdn}/${src}', post)!
		}
	})!
}

// images takes the images out of a post, and sorts them by their "order". Those with the same one keep
// their places, which V's sort() does not promise.
fn images(post Value) ![]Value {
	if !post.is_dict() {
		return value.new_error('AttributeError', "'${post.type_name()}' object has no attribute 'pop'")
	}
	mut imgs := []Value{}
	if !post.has('images') {
		return imgs
	}
	for img in post.pop('images').iter()! {
		order := img.get_or('order', 0)
		if !order.is_number() {
			return value.new_error('TypeError', "'>=' not supported between instances of '${order.type_name()}' and 'int'")
		}
		if order.compare(v(0))! < 0 {
			continue
		}
		mut pos := imgs.len
		for pos > 0 && order.compare(imgs[pos - 1].get_or('order', 0))! < 0 {
			pos--
		}
		imgs.insert(pos, img)
	}
	return imgs
}

struct CaraPost {
	extractor.Extractor
}

fn (mut x CaraPost) items() ! {
	post_items(mut x)!
}

fn (mut x CaraPost) posts(emit Emit) ! {
	url := '${x.root}/api/posts/${x.group(0)}'
	emit(x.request_json(url)!.at('data')!)!
}

struct CaraUser {
	extractor.Extractor
}

fn (mut x CaraUser) items() ! {
	post_items(mut x)!
}

fn (mut x CaraUser) posts(emit Emit) ! {
	url := 'https://cara.app/api/posts/getAllByUser'
	params := value.dict({
		'slug': v(x.group(0))
		'take': v(15)
		'skip': value.none_
	})

	for {
		data := x.request_json(url, params: params)!

		imgs := data.get('data')
		if !imgs.truthy() {
			break
		}
		for img in imgs.iter()! {
			emit(img)!
		}

		paging := data.get('paging')
		if !paging.is_dict() {
			break
		}
		params.update(paging)
		skip, take := params.get('skip'), params.get('take')
		if !skip.is_int() || !take.is_int() {
			break
		}
		params.set('skip', skip.int() + take.int())
	}
}
