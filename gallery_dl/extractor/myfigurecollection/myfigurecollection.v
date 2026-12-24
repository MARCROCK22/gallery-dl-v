// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://myfigurecollection.net/
module myfigurecollection

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?myfigurecollection\.net'

// site is what the classes have in common.
const site = Class{
	category: 'myfigurecollection'
	parent:   true
	root:     'https://myfigurecollection.net'
}

pub const classes = [
	Class{
		...site
		name:          'MyfigurecollectionItemExtractor'
		subcategory:   'item'
		directory_fmt: ['{category}', 'Items']
		filename_fmt:  '{id}_{num:>02}_{filename}.{extension}'
		archive_fmt:   'i{id}_{num}'
		pattern:       base_pattern + r'/item/(\d+)'
		example:       'https://myfigurecollection.net/item/12345'
		new:           fn () Site {
			return &Item{}
		}
	},
	Class{
		...site
		name:          'MyfigurecollectionPictureExtractor'
		subcategory:   'picture'
		directory_fmt: ['{category}', '{user}', 'Photos']
		filename_fmt:  '{id} {title}.{extension}'
		archive_fmt:   'p{id}'
		pattern:       base_pattern + r'/picture/(\d+)'
		example:       'https://myfigurecollection.net/picture/12345'
		new:           fn () Site {
			return &Picture{}
		}
	},
	Class{
		...site
		name:          'MyfigurecollectionArticleExtractor'
		subcategory:   'article'
		directory_fmt: ['{category}', '{user}', 'Articles', '{date:%Y-%m-%d} {id} {title}']
		filename_fmt:  '{num:>02}.{extension}'
		archive_fmt:   'a{id}_{num}'
		pattern:       base_pattern + r'/blogpost/(\d+)'
		example:       'https://myfigurecollection.net/blogpost/12345'
		new:           fn () Site {
			return &Article{}
		}
	},
	Class{
		...site
		name:        'MyfigurecollectionUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + r'/profile/([^/?#]+)/?(?:$|\?|#)'
		example:     'https://myfigurecollection.net/profile/USER'
		new:         fn () Site {
			return &User{}
		}
	},
	Class{
		...site
		name:        'MyfigurecollectionUserCollectionExtractor'
		subcategory: 'user-collection'
		pattern:     base_pattern + r'/(?:profile/([^/?#]+)/collection|\?(mode=view&username=[^&#]+&tab=collection[^#]*))'
		example:     'https://myfigurecollection.net/profile/USER/collection/'
		new:         fn () Site {
			return &UserCollection{}
		}
	},
	Class{
		...site
		name:        'MyfigurecollectionUserPicturesExtractor'
		subcategory: 'user-pictures'
		pattern:     base_pattern + r'/(?:profile/([^/?#]+)/pictures|\?(mode=view&username=[^&#]+&tab=pictures[^#]*))'
		example:     'https://myfigurecollection.net/profile/USER/pictures/'
		new:         fn () Site {
			return &UserPictures{}
		}
	},
	Class{
		...site
		name:        'MyfigurecollectionUserArticlesExtractor'
		subcategory: 'user-articles'
		pattern:     base_pattern + r'/(?:profile/([^/?#]+)/blogposts|\?(mode=view&username=[^&#]+&tab=blogposts[^#]*))'
		example:     'https://myfigurecollection.net/profile/USER/blogposts/'
		new:         fn () Site {
			return &UserArticles{}
		}
	},
]

const find_ids = re.re(r'<a href="/\w+/(\d+)')
const find_images = re.re(r'<img[^>]*? alt="([^"]+)')

// Myfigurecollection is the base of the myfigurecollection extractors.
struct Myfigurecollection {
	extractor.Extractor
}

// pagination emits the IDs of all pages.
fn (mut x Myfigurecollection) pagination(params Value, emit Emit) ! {
	url := x.root + '/'
	mut pnum := text.parse_int(params.get('page'), 1)
	params.set('page', pnum)

	for {
		page := x.request(url, params: params)!.text()
		results, end := text.extract(page, '<div class="results">', '<div class="results-count">')
		if end == 0 {
			// upstream searches in None
			return value.new_error('TypeError', 'expected string or bytes-like object')
		}

		for id in find_ids.findall(results) {
			emit(v(id))!
		}

		pos := text.index(page, 'nav-current', end) or { break }
		text.index(page, '"nav-page', pos) or { break }
		pnum++
		params.set('page', pnum)
	}
}

// queue sends the pages with the IDs that pagination() emits to the extractor for them.
fn (mut x Myfigurecollection) queue(base string, cls_name string) Emit {
	data := value.dict({
		'_extractor': v(cls_name)
	})
	return fn [mut x, base, data] (item_id Value) ! {
		x.yield_queue(base + item_id.str(), data)!
	}
}

struct Item {
	Myfigurecollection
}

fn (mut x Item) items() ! {
	item_id := x.group(0)
	mut extr := text.extract_from(x.request('${x.root}/item/${item_id}')!.text())

	item := new_dict()
	item.set('id', item_id)
	item.set('title_html', text.unescape(extr.get('property="og:title" content="', '"')))
	item.set('post_url', text.unescape(extr.get('property="og:url" content="', '"')))
	pictures := extr.get('name="pictures" content="', '"')
	item.set('Category', split(extr.get('class="data-label">Categor', '</div></div>'))!)
	item.set('classification', split_meta(extr.get('class="data-label">Classificatio',
		'</div></div>')))
	item.set('title', rm(extr.get('class="data-label">Title', '</div></div>')))
	item.set('origin', split(extr.get('class="data-label">Origi', '</div></div>'))!)
	item.set('character', split(extr.get('class="data-label">Characte', '</div></div>'))!)
	item.set('company', split_meta(extr.get('class="data-label">Compan', '</div></div>')))
	item.set('artist', split_meta(extr.get('class="data-label">Artis', '</div></div>')))
	item.set('release', parse_releases(extr.get('class="data-label">Releas',
		'</div></div><div class="data-field"><div class="data-l'))!)
	material := rm(extr.get('abel">Materia', '</div></div>'))
	item.set('material', if material != '' { v(material.split(' , ')) } else { v('') })
	item.set('dimensions', rm(extr.get('abel">Dimensio', '</div></div>')))
	item.set('various', rm(extr.get('abel">Variou', '</div></div>')))
	item.set('tags', tags_of(extr.get('<div class="object-tags">', '</section>')))

	files := util.json_loads(text.unquote(pictures))!
	item.set('count', files.len())

	x.yield_directory(item)!
	for i, file in files.iter()! {
		item.set('num', i + 1)
		url := file.at('src')!.str()
		item.set('width', file.at('w')!)
		item.set('height', file.at('h')!)
		text.nameext_from_url(url, item)
		if !item.get('filename').truthy() {
			item.set('filename', item_id)
			item.set('extension', 'jpg')
		}
		x.yield_url(url, item)!
	}
}

fn parse_releases(html string) ![]string {
	mut results := []string{}
	for item in split_rest(html, '<div class="data-value">') {
		date := text.extr_opt(item, '>', '<') or {
			return value.new_error('AttributeError', "'NoneType' object has no attribute 'split'")
		}
		_, date_end := text.extract(item, '>', '<')
		typ, type_end := text.extract(item, '<em>', '<', date_end)
		price, _ := text.extract(item, '<br/>', '(', type_end)

		parts := date.split('/')
		mut name := ''
		if parts.len > 2 {
			name = '${parts[2]}-${parts[1]}-${parts[0]}'
		} else if parts.len < 2 {
			results << text.remove_html(item)
			continue
		} else {
			name = '${parts[1]}-${parts[0]}'
		}
		if price != '' {
			name = '${name}: ${text.strip(price.replace('<small>', ''))}'
		}
		if typ != '' {
			name = '${name} (${typ})'
		}
		results << name
	}
	return results
}

// post_info extracts what pictures and articles have in common.
fn post_info(item_id string, mut extr text.ExtractFrom) Value {
	item := new_dict()
	item.set('id', item_id)
	item.set('title', text.unescape(extr.get('property="og:title" content="', '"')))
	item.set('post_url', text.unescape(extr.get('property="og:url" content="', '"')))
	item.set('Category', text.split_html(extr.get('class="categories">', '</div></div><')))
	item.set('user', text.remove_html(extr.get('<section>', '</a><span')))
	item.set('date', dt.parse(extr.get('<span title="', '"'), '%m/%d/%Y, %H:%M:%S'))
	return item
}

struct Picture {
	Myfigurecollection
}

fn (mut x Picture) items() ! {
	item_id := x.group(0)
	mut extr := text.extract_from(x.request('${x.root}/picture/${item_id}')!.text())

	item := post_info(item_id, mut extr)
	url := extr.get('the-picture"><a href="', '"')
	item.set('url', url)
	mut width := extr.get('<a class="size', '>')
	if width != '' {
		width = extr.get('', '&times;')
	}
	item.set('width', text.parse_int(width))
	item.set('height', text.parse_int(extr.get('', ' ')))
	item.set('size', text.parse_bytes(extr.get('(', 'iB')))
	item.set('description', extr.get('<div class="bbcode">', '</div>'))
	item.set('tags', tags_of(extr.get('<div class="object-tags">', '</section>')))

	x.yield_directory(item)!
	x.yield_url(url, text.nameext_from_url(url, item))!
}

struct Article {
	Myfigurecollection
}

fn (mut x Article) items() ! {
	item_id := x.group(0)
	mut extr := text.extract_from(x.request('${x.root}/blogpost/${item_id}')!.text())

	item := post_info(item_id, mut extr)
	body := extr.get('eBody"><div class="bbcode">', '</div></div></div></div><div')
	item.set('body', body)
	item.set('views', extr.get('>', ' ').replace(',', ''))
	item.set('likes', extr.get('>', ' ').replace(',', ''))
	item.set('comments', extr.get('/comments/">', ' ').replace(',', ''))
	item.set('tags', tags_of(extr.get('<div class="object-tags">', '</section>')))

	files := find_images.findall(body)
	item.set('count', files.len)

	x.yield_directory(item)!
	for i, url in files {
		item.set('num', i + 1)
		x.yield_url(url, text.nameext_from_url(url, item))!
	}
}

struct User {
	Myfigurecollection
}

fn (mut x User) items() ! {
	base := '${x.root}/profile/${x.group(0)}/'
	x.dispatch_extractors([
		['MyfigurecollectionUserCollectionExtractor', base + 'collection/'],
		['MyfigurecollectionUserPicturesExtractor', base + 'pictures/'],
		['MyfigurecollectionUserArticlesExtractor', base + 'blogposts/'],
	],
		default: ['user-pictures']
	)!
}

struct UserCollection {
	Myfigurecollection
}

fn (mut x UserCollection) items() ! {
	username, query := x.group(0), x.group(1)
	params := if username != '' {
		value.dict({
			'mode':       v('view')
			'username':   v(username)
			'tab':        v('collection')
			'status':     v('2')
			'current':    v('keywords')
			'rootId':     v('-1')
			'categoryId': v('-1')
			'output':     v('2')
			'sort':       v('category')
			'order':      v('asc')
			'_tb':        v('user')
			'page':       v(1)
		})
	} else {
		text.parse_query(query)
	}

	x.pagination(params, x.queue(x.root + '/item/', 'MyfigurecollectionItemExtractor'))!
}

struct UserPictures {
	Myfigurecollection
}

fn (mut x UserPictures) items() ! {
	username, query := x.group(0), x.group(1)
	queue := x.queue(x.root + '/picture/', 'MyfigurecollectionPictureExtractor')
	if username == '' {
		x.pagination(text.parse_query(query), queue)!
		return
	}

	params := value.dict({
		'mode':       v('view')
		'username':   v(username)
		'tab':        v('pictures')
		'current':    v('tags')
		'categoryId': v('0')
		'albumId':    v('-1')
		'sort':       v('date')
		'order':      v('desc')
		'_tb':        v('user')
		'page':       v(1)
	})

	page := x.request('${x.root}/profile/${username}/pictures/')!.text()
	categories := text.extr(page, 'class="object-categories', '</div>')
	for cid in text.extract_iter(categories, 'picture-category-', '"') {
		params.set('categoryId', cid)
		x.pagination(params.copy(), queue)!
	}
}

struct UserArticles {
	Myfigurecollection
mut:
	last string // the ID before
}

fn (mut x UserArticles) items() ! {
	username, query := x.group(0), x.group(1)
	params := if username != '' {
		value.dict({
			'mode':       v('view')
			'username':   v(username)
			'tab':        v('blogposts')
			'current':    v('keywords')
			'sort':       v('date')
			'order':      v('desc')
			'categoryId': v('-1')
			'isSelected': v('0')
			'_tb':        v('user')
			'page':       v('1')
		})
	} else {
		text.parse_query(query)
	}

	queue := x.queue(x.root + '/blogpost/', 'MyfigurecollectionArticleExtractor')
	// util.unique_sequence()
	x.pagination(params, fn [mut x, queue] (item_id Value) ! {
		if item_id.str() != x.last {
			x.last = item_id.str()
			queue(item_id)!
		}
	})!
}

// split_rest is Python's html.split(sep)[1:].
fn split_rest(html string, sep string) []string {
	return html.split(sep)#[1..]
}

// tags_of are the texts of the links, without the numbers between them.
fn tags_of(html string) []string {
	mut tags := []string{}
	for i, tag in text.split_html(html) {
		if i % 2 == 0 {
			tags << tag
		}
	}
	return tags
}

fn split(html string) ![]string {
	if html == '' {
		return []
	}
	results := text.split_html(html)
	if results.len == 0 {
		return value.new_error('IndexError', 'list assignment index out of range')
	}
	return results[1..]
}

fn split_meta(html string) []string {
	mut results := []string{}
	for item in split_rest(html, '<meta ') {
		before := if pos := item.index('</span>') {
			item[..pos]
		} else {
			value.slice(item, 0, -1) // upstream's item[:-1]
		}
		mut name := text.unescape(before.all_after_last('>'))
		role := text.extr(item, '<em>', '<')
		if role != '' {
			name = '${name} (${text.unescape(role)})'
		}
		results << name
	}
	return results
}

fn rm(html string) string {
	return if html != '' { text.unescape(text.remove_html(html.all_after_first('>'))) } else { '' }
}
