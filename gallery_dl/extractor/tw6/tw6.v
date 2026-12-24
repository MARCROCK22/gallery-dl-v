// Copyright 2026 Mike Fährmann
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tw6.jp/
module tw6

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?tw6\.jp/gallery'

// site is what the classes have in common.
const site = Class{
	category:      'tw6'
	directory_fmt: ['{category}', '{master_name}']
	filename_fmt:  '{character_name}_{illust_id}.{extension}'
	archive_fmt:   '{illust_id}'
	root:          'https://tw6.jp'
}

pub const classes = [
	Class{
		...site
		name:        'Tw6UserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/master/?\?master_id=(\d+)'
		example:     'https://tw6.jp/gallery/master/?master_id=12345'
		new:         fn () Site {
			return &Tw6User{}
		}
	},
	Class{
		...site
		name:        'Tw6PostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/?\?id=(\d+)'
		example:     'https://tw6.jp/gallery/?id=12345'
		new:         fn () Site {
			return &Tw6Post{}
		}
	},
	Class{
		...site
		name:          'Tw6SearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search_tags}']
		pattern:       base_pattern + r'/search/?\?([^#]+)'
		example:       'https://tw6.jp/gallery/search?word=QUERY'
		new:           fn () Site {
			return &Tw6Search{}
		}
	},
]

struct Tw6 {
	extractor.Extractor
}

// Tw6Site is a site whose items() is post_items().
interface Tw6Site {
	Site
mut:
	posts(emit Emit) !
}

// post_items is Tw6Extractor.items().
fn post_items(mut s Tw6Site) ! {
	mut x := s.base()
	s.posts(fn [mut x] (post Value) ! {
		url := post.at('image_url')!.str()
		text.nameext_from_url(url, post)
		x.yield_directory(post)!
		x.yield_url(url, post)!
	})!
}

fn (mut x Tw6) pagination(params Value, emit Emit) ! {
	url := x.root + '/api/illust_search'
	params.set('n', 0)

	for {
		data := x.request_json(url, params: params)!

		if !data.truthy() {
			break
		}
		for post in data.iter()! {
			emit(post)!
		}

		params.set('n', params.get('n').int() + 1)
	}
}

struct Tw6User {
	Tw6
}

fn (mut x Tw6User) items() ! {
	post_items(mut x)!
}

fn (mut x Tw6User) posts(emit Emit) ! {
	files := x.config('files', v(true))
	x.kwdict.set('master_id', x.group(0))

	if !files.truthy() {
		return
	}
	names := if files.is_str() {
		files.str().split(',')
	} else if files.is_list() {
		files.strings()
	} else {
		['profile', 'gallery']
	}

	// the profile is requested before the first page of the gallery, even if it comes last
	mut profiles := map[int][]Value{}
	for i, name in names {
		match name {
			'profile' { profiles[i] = x.posts_profile()! }
			'gallery' {}
			else { return value.new_error('KeyError', v(name).repr()) }
		}
	}
	for i, name in names {
		if name == 'gallery' {
			x.posts_gallery(emit)!
			continue
		}
		for file in profiles[i] or { []Value{} } {
			emit(file)!
		}
	}
}

fn (mut x Tw6User) posts_profile() ![]Value {
	master_id := x.group(0)
	url := '${x.root}/gallery/master/?master_id=${master_id}'
	page := x.request(url)!.text()

	name := text.extr(page, 'data-value="master_id:', '"')
	if name != '' {
		x.kwdict.set('master_name', text.unescape(name))
	}

	mut files := []Value{}
	top := text.extr(page, 'class="top-img', '</')
	if top != '' {
		files << value.dict({
			'character_name': v('master')
			'illust_id':      v('m${master_id}_top')
			'image_url':      v(text.unescape(text.extr(top, 'src="', '"')))
			'alt':            v(text.unescape(text.extr(top, 'alt="', '"')))
		})
	}
	desc := text.rextr(page, '</h1>', '<hr>')
	for i, img in text.extract_iter(desc, '<img', '>') {
		files << value.dict({
			'character_name': v('master')
			'illust_id':      v('m${master_id}_p${i + 1:02}')
			'image_url':      v(text.unescape(text.extr(img, 'src="', '"')))
		})
	}
	return files
}

fn (mut x Tw6User) posts_gallery(emit Emit) ! {
	x.pagination(value.dict({
		'master_id': v(x.group(0))
		'goods':     v('all')
	}), emit)!
}

struct Tw6Post {
	Tw6
}

fn (mut x Tw6Post) items() ! {
	post_items(mut x)!
}

fn (mut x Tw6Post) posts(emit Emit) ! {
	pid := text.parse_int(x.group(0))
	first := value.new_list()
	x.pagination(value.dict({
		'last_id': v(pid)
		'goods':   v('all')
	}), fn [first] (post Value) ! {
		first.push(post)
		return value.stop_iteration()
	}) or { value.stopped(err)! }

	for post in first.arr() {
		if post.truthy() && post.at('gallery_image_id')! == v(pid) {
			emit(post)!
		}
	}
}

struct Tw6Search {
	Tw6
}

fn (mut x Tw6Search) items() ! {
	post_items(mut x)!
}

fn (mut x Tw6Search) posts(emit Emit) ! {
	params := text.parse_query(x.group(0))
	x.kwdict.set('search', params)
	x.kwdict.set('search_tags', params.get('word'))
	x.pagination(params, emit)!
}
