// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://e-shuushuu.net/
module eshuushuu

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?e\-shuushuu\.net'

// site is what the classes have in common.
const site = Class{
	category:         'eshuushuu'
	archive_fmt:      '{image_id}'
	root:             'https://e-shuushuu.net'
	useragent:        util.useragent_gallerydl
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'EshuushuuPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/images/(\d+)'
		example:     'https://e-shuushuu.net/images/12345'
		new:         fn () Site {
			return &EshuushuuPost{}
		}
	},
	Class{
		...site
		name:          'EshuushuuSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + r'/search\?([^&#]+)'
		example:       'https://e-shuushuu.net/search?tags=123'
		new:           fn () Site {
			return &EshuushuuSearch{}
		}
	},
	Class{
		...site
		name:          'EshuushuuPopularExtractor'
		subcategory:   'popular'
		directory_fmt: ['{category}', 'Popular']
		pattern:       base_pattern + r'/images/top(?:\?([^&#]+))?'
		example:       'https://e-shuushuu.net/images/top'
		new:           fn () Site {
			return &EshuushuuPopular{}
		}
	},
	Class{
		...site
		name:          'EshuushuuRecommendedExtractor'
		subcategory:   'recommended'
		directory_fmt: ['{category}', 'Recommended']
		pattern:       base_pattern + r'/recommended(?:\?([^&#]+))?'
		example:       'https://e-shuushuu.net/recommended'
		new:           fn () Site {
			return &EshuushuuRecommended{}
		}
	},
]

struct Eshuushuu {
	extractor.Extractor
}

fn (mut x Eshuushuu) post_items(posts fn (Emit) !) ! {
	posts(fn [mut x] (post Value) ! {
		ext := post.at('ext')!
		post.delete('ext')
		post.set('extension', ext)
		post.set('date', dt.parse_iso(post.at('date_added')!))

		if x.config('tags', v(true)).truthy() {
			tags := new_dict()
			for tag in post.at('tags')!.iter()! {
				typ := text.lower(tag.at('type_name')!.as_str('lower')!)
				tags.setdefault(typ, new_list()).push(tag.at('title')!)
			}
			for typ, values in tags.items() {
				post.set('tags_' + typ, values)
			}
		}
		titles := new_list()
		for tag in post.at('tags')!.iter()! {
			titles.push(tag.at('title')!)
		}
		post.set('tags', titles)

		x.yield_directory(post)!
		x.yield_url(post.at('url')!.str(), post)!
	})!
}

fn (mut x Eshuushuu) pagination(url string, init bool, emit Emit) ! {
	params := text.parse_query(x.group(0))
	mut page := text.parse_int(params.get('page'), 1)
	params.set('page', page)
	params.set('x-sveltekit-invalidated', '01')
	mut first := init

	for {
		mut data := x.request_json(url, params: params)!

		if !data.has('nodes') {
			x.log.debug(data.str())
			if data.has('location') {
				return exception.abort("Redirect to '${data.at('location')!}'")
			}
			break
		}

		for node in data.at('nodes')!.iter()! {
			if !node.is_dict() {
				return value.new_error('AttributeError',
					"'${node.type_name()}' object has no attribute 'get'")
			}
			if node.get('type') == v('data') {
				data = unpack(node.at('data')!)!

				if first {
					first = false
					mut chips := []string{}
					for chip in data.at('searchChips')!.iter()! {
						name := chip.get('name')
						chips << if name.truthy() {
							name.str()
						} else {
							'${chip.at('key')!}:${chip.at('value')!}'
						}
					}
					x.kwdict.set('search_tags', chips.join(', '))
				}

				for image in data.at('images')!.iter()! {
					emit(image)!
				}
				break
			}
		}

		last := is_last_page(data) or {
			x.log.traceback(err)
			break
		}
		if last {
			break
		}

		page++
		params.set('page', page)
	}
}

fn is_last_page(data Value) !bool {
	page := data.at('page')!
	per_page := data.at('per_page')!
	for number in [page, per_page] {
		if !number.is_int() {
			return value.new_error('TypeError', "unsupported operand type(s) for *: '${page.type_name()}' and '${per_page.type_name()}'")
		}
	}
	return v(page.int() * per_page.int()).compare(data.at('total')!)! >= 0
}

struct EshuushuuPost {
	Eshuushuu
}

fn (mut x EshuushuuPost) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		url := '${x.root}/api/v1/images/${x.group(0)}'
		emit(x.request_json(url)!)!
	})!
}

struct EshuushuuSearch {
	Eshuushuu
}

fn (mut x EshuushuuSearch) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		url := x.root + '/search/__data.json'
		x.pagination(url, true, emit)!
	})!
}

struct EshuushuuPopular {
	Eshuushuu
}

fn (mut x EshuushuuPopular) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		url := x.root + '/images/top/__data.json'
		x.pagination(url, false, emit)!
	})!
}

struct EshuushuuRecommended {
	Eshuushuu
}

fn (mut x EshuushuuRecommended) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		url := x.root + '/recommended/__data.json'
		x.pagination(url, false, emit)!
	})!
}

// unpack resolves the references in the data of a page of SvelteKit: a list whose dicts and lists
// have the indices of their values.
fn unpack(pack Value) !Value {
	return resolve(pack, pack.idx(0)!)!
}

fn resolve(pack Value, item Value) !Value {
	if item.is_dict() {
		if item.values().all(is_index(it)) {
			for key, index in item.items() {
				item.set(key, referenced(pack, index)!)
			}
		}
	} else if item.is_list() {
		if item.arr().all(is_index(it)) {
			for i, index in item.arr() {
				item.set_idx(i, referenced(pack, index)!)!
			}
		}
	}
	return item
}

fn is_index(x Value) bool {
	return x.is_int() && !x.is_bool()
}

fn referenced(pack Value, index Value) !Value {
	return if index.int() >= 0 {
		resolve(pack, pack.idx(int(index.int()))!)!
	} else {
		value.none_
	}
}
