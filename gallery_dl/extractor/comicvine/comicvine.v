// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://comicvine.gamespot.com/
module comicvine

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		name:          'ComicvineTagExtractor'
		category:      'comicvine'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{tag}']
		archive_fmt:   '{id}'
		root:          'https://comicvine.gamespot.com'
		pattern:       r'(?:https?://)?comicvine\.gamespot\.com(/([^/?#]+)/(\d+-\d+)/images/.*)'
		example:       'https://comicvine.gamespot.com/TAG/123-45/images/'
		new:           fn () Site {
			return &ComicvineTag{}
		}
	},
]

// Extractor for a gallery on comicvine.gamespot.com
struct ComicvineTag {
	booru.BooruExtractor
mut:
	path        string
	object_name string
	object_id   string
}

fn (mut x ComicvineTag) setup() ! {
	x.path, x.object_name, x.object_id = x.group(0), x.group(1), x.group(2)
}

fn (mut x ComicvineTag) init() ! {
	x.per_page = 1000
}

fn (mut x ComicvineTag) items() ! {
	booru.items(mut x)!
}

fn (mut x ComicvineTag) metadata() !Value {
	return value.dict({
		'tag': v(text.unquote(x.object_name))
	})
}

fn (mut x ComicvineTag) posts(emit Emit) ! {
	url := x.root + '/js/image-data.json'
	page := x.request(x.root + x.path)!.text()
	mut start := x.page_start
	params := value.dict({
		'images': text.extract_value(page, 'data-gallery-id="', '"')
		'start':  v(start)
		'count':  v(x.per_page)
		'object': v(x.object_id)
	})

	for {
		images := x.request_json(url, params: params)!.at('images')!
		for post in images.iter()! {
			emit(post)!
		}

		if images.len() < x.per_page {
			return
		}
		start += x.per_page
		params.set('start', start)
	}
}

fn (mut x ComicvineTag) skip_files(num int) !int {
	x.page_start = num
	return num
}

fn (mut x ComicvineTag) file_url(post Value) !Value {
	return post.at('original')!
}

fn (mut x ComicvineTag) prepare(post Value) ! {
	post.set('date', dt.parse(post.at('dateCreated')!, '%a, %b %d %Y'))
	mut tags := []Value{}
	for tag in post.at('tags')!.iter()! {
		name := tag.at('name')!
		if name.truthy() {
			tags << name
		}
	}
	post.set('tags', tags)
}
