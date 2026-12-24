// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://booth.pm/
module booth

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_list, v }

// site is what the classes have in common.
const site = Class{
	category:         'booth'
	directory_fmt:    ['{category}', '{shop[name]}', '{id} {name}']
	filename_fmt:     '{num:>02} {filename}.{extension}'
	archive_fmt:      '{id}_{filename}'
	root:             'https://booth.pm'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'BoothItemExtractor'
		subcategory: 'item'
		pattern:     r'(?:https?://)?(?:[\w-]+\.)?booth\.pm/(?:[a-z]{2}(?:-[^/?#]+)?/)?items/(\d+)'
		example:     'https://booth.pm/ja/items/12345'
		new:         fn () Site {
			return &BoothItem{}
		}
	},
	Class{
		...site
		name:        'BoothShopExtractor'
		subcategory: 'shop'
		pattern:     r'(?:https?://)?([\w-]+\.)booth\.pm/'
		example:     'https://SHOP.booth.pm/'
		new:         fn () Site {
			return &BoothShop{}
		}
	},
	Class{
		...site
		name:        'BoothCategoryExtractor'
		subcategory: 'category'
		pattern:     r'(?:https?://)?booth\.pm(/[a-z]{2}(?:-[^/?#]+)?/browse/.+)'
		example:     'https://booth.pm/ja/browse/CATEGORY'
		new:         fn () Site {
			return &BoothCategory{}
		}
	},
]

// Booth is the base of the booth extractors.
struct Booth {
	extractor.Extractor
}

fn (mut x Booth) init() ! {
	x.cookies.set('adult', 't', '.booth.pm')
}

// pagination emits the items of all pages: their data with `json`, or else their URLs.
fn (mut x Booth) pagination(url_ string, json bool, emit Emit) ! {
	mut url := url_
	for {
		page := x.request(url)!.text()

		if json {
			for item in text.extract_iter(page, ' data-item="', '"') {
				emit(util.json_loads(text.unescape(item))!)!
			}
		} else {
			for item in text.extract_iter(page, 'item-card__title', '</div>') {
				emit(v(text.unescape(text.extr(item, 'href="', '"'))))!
			}
		}

		next := text.extr(page, 'rel="next" class="nav-item" href="', '"')
		if next == '' {
			break
		}
		url = x.root + text.unescape(next)
	}
}

struct BoothItem {
	Booth
}

fn (mut x BoothItem) items() ! {
	item_url := '${x.root}/ja/items/${x.group(0)}'
	mut headers := http.new_headers({
		'Accept':       'application/json'
		'Content-Type': 'application/json'
	})
	headers.set_none('X-CSRF-Token')
	headers.set('Sec-Fetch-Dest', 'empty')
	headers.set('Sec-Fetch-Mode', 'cors')
	headers.set('Sec-Fetch-Site', 'same-origin')
	headers.set('Priority', 'u=4')

	fallback := x.config('strategy') == v('fallback')
	mut page := ''
	mut item := value.none_
	if fallback {
		item = x.request_json(item_url + '.json', headers: headers)!
	} else {
		page = x.request(item_url)!.text()
		headers.set('X-CSRF-Token', text.extr(page, 'name="csrf-token" content="', '"'))
		item = x.request_json(item_url + '.json', headers: headers, interval: false)!
	}

	item.set('booth_category', item.pop('category'))
	item.set('date', dt.parse_iso(item.at('published_at')!))
	tags := new_list()
	for tag in item.at('tags')!.iter()! {
		tags.push(tag.at('name')!)
	}
	item.set('tags', tags)

	shop := item.at('shop')!
	shop.set('id', text.parse_int(nth(text.rsplit(shop.at('thumbnail_url')!.as_str('rsplit')!, '/',
		3), 1)!))

	files := extract_files(item, page, fallback)!
	if files.len > 0 {
		item.set('count', files.len)
		shop.set('uuid', nth(files[0].at('url')!.str().split_nth('/', 5), 3)!)
	} else {
		item.set('count', 0)
		shop.set('uuid', value.custom_none)
	}

	x.yield_directory(item)!
	for i, file in files {
		url := file.at('url')!.str()
		file.set('num', i + 1)
		text.nameext_from_url(url, file)
		x.yield_url(url, item.merge(file))!
	}
}

fn nth(parts []string, i int) !string {
	return parts[i] or { return value.new_error('IndexError', 'list index out of range') }
}

// extract_files are the files of an item: those of its page, or those of its data with the
// 'fallback' strategy.
fn extract_files(item Value, page string, fallback bool) ![]Value {
	images := item.at('images')!
	item.delete('images')

	mut files := []Value{}
	if fallback {
		for image in images.iter()! {
			url := image.at('original')!.as_str('replace')!.replace('_base_resized', '')
			files << value.dict({
				'url':       v(url)
				'_fallback': v(fallback_urls(url))
			})
		}
		return files
	}

	for url in text.extract_iter(page, 'data-origin="', '"') {
		files << value.dict({
			'url': v(url)
		})
	}
	return files
}

struct BoothShop {
	Booth
}

fn (mut x BoothShop) setup() ! {
	x.root = text.root_from_url(x.url)
}

fn (mut x BoothShop) items() ! {
	x.pagination(x.root + '/items', true, fn [mut x] (item Value) ! {
		item.set('_extractor', 'BoothItemExtractor')
		x.yield_queue(item.at('shop_item_url')!.str(), item)!
	})!
}

struct BoothCategory {
	Booth
}

fn (mut x BoothCategory) items() ! {
	data := value.dict({
		'_extractor': v('BoothItemExtractor')
	})
	x.pagination(x.root + x.group(0), false, fn [mut x, data] (url Value) ! {
		x.yield_queue(url.str(), data)!
	})!
}

fn fallback_urls(url string) []string {
	base := value.slice(url, 0, -3)
	return [
		base + 'jpeg',
		base + 'png',
		base + 'webp',
	]
}
