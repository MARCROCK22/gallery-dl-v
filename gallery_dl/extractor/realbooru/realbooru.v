// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://realbooru.com/
module realbooru

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?realbooru\.com'

// site is what the classes have in common.
const site = Class{
	category:     'realbooru'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	root:         'https://realbooru.com'
}

pub const classes = [
	Class{
		...site
		name:          'RealbooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/index\.php\?page=post&s=list&tags=([^&#]*)'
		example:       'https://realbooru.com/index.php?page=post&s=list&tags=TAG'
		new:           fn () Site {
			return &RealbooruTag{}
		}
	},
	Class{
		...site
		name:          'RealbooruFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'favorites', '{favorite_id}']
		archive_fmt:   'f_{favorite_id}_{id}'
		pattern:       base_pattern + r'/index\.php\?page=favorites&s=view&id=(\d+)'
		example:       'https://realbooru.com/index.php?page=favorites&s=view&id=12345'
		new:           fn () Site {
			return &RealbooruFavorite{}
		}
	},
	Class{
		...site
		name:          'RealbooruPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool} {pool_name}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       base_pattern + r'/index\.php\?page=pool&s=show&id=(\d+)'
		example:       'https://realbooru.com/index.php?page=pool&s=show&id=12345'
		new:           fn () Site {
			return &RealbooruPool{}
		}
	},
	Class{
		...site
		name:        'RealbooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/index\.php\?page=post&s=view&id=(\d+)'
		example:     'https://realbooru.com/index.php?page=post&s=view&id=12345'
		new:         fn () Site {
			return &RealbooruPost{}
		}
	},
]

struct Realbooru {
	booru.BooruExtractor
}

fn (mut x Realbooru) parse_post(post_id string) !Value {
	url := '${x.root}/index.php?page=post&s=view&id=${post_id}'
	page := x.request(url)!.text()
	mut extr := text.extract_from(page)
	rating := extr.get('name="rating" content="', '"')
	extr.get('class="container"', '>')

	post := new_dict()
	post.set('id', post_id)
	post.set('rating', match rating {
		'adult' { 'e' }
		'' { '?' }
		else { value.slice(rating, 0, 1) }
	})
	file_url := extr.get('src="', '"')
	post.set('file_url', file_url)
	post.set('_fallback', if file_url.ends_with('.mp4') {
		[extr.get('src="', '"')]
	} else {
		[]string{}
	})
	post.set('created_at', extr.get('>Posted at ', ' by '))
	post.set('uploader', extr.get('>', '<'))
	post.set('score', extr.get('">', '<'))
	tags_container := extr.get('<br />', '</div>')
	post.set('tags', tags_container)
	post.set('title', extr.get('id="title" style="width: 100%;" value="', '"'))
	post.set('source', extr.get('d="source" style="width: 100%;" value="', '"'))

	mut tags := []string{}
	mut tags_categories := map[string][]string{}
	pattern := re.re(r'<a class="(?:tag-type-)?([^"]+).*?;tags=([^"&]+)')
	for m in pattern.findall_groups(tags_container) {
		tag := text.unescape(text.unquote(m[1]))
		tags << tag
		tags_categories[m[0]] << tag
	}
	for key, val in tags_categories {
		post.set('tags_' + key, val.join(', '))
	}
	tags.sort()

	post.set('tags', tags.join(', '))
	_, _, name := text.rpartition(file_url, '/')
	post.set('md5', name.all_before('.'))
	return post
}

fn (mut x Realbooru) skip_files(num int) !int {
	x.page_start += num
	return num
}

fn (mut x Realbooru) prepare(post Value) ! {
	post.set('date', dt.parse(post.at('created_at')!, '%b, %d %Y'))
}

fn (mut x Realbooru) pagination(params Value, begin string, end string, emit Emit) ! {
	url := x.root + '/index.php'
	threshold := x.per_page - 10
	mut pid := x.page_start

	for {
		params.set('pid', pid)
		page := x.request(url, params: params)!.text()

		mut cnt := 0
		for post_id in text.extract_iter(page, begin, end) {
			cnt++
			emit(x.parse_post(post_id)!)!
		}

		if cnt < threshold {
			break
		}
		pid += cnt
	}
}

struct RealbooruTag {
	Realbooru
mut:
	tags_ string
}

fn (mut x RealbooruTag) init() ! {
	x.per_page = 42
}

fn (mut x RealbooruTag) items() ! {
	booru.items(mut x)!
}

fn (mut x RealbooruTag) metadata() !Value {
	x.tags_ = text.unquote(x.group(0).replace('+', ' '))
	return value.dict({
		'search_tags': v(x.tags_)
	})
}

fn (mut x RealbooruTag) posts(emit Emit) ! {
	x.pagination(value.dict({
		'page': v('post')
		's':    v('list')
		'tags': v(x.tags_)
	}), '<a id="p', '"', emit)!
}

struct RealbooruFavorite {
	Realbooru
}

fn (mut x RealbooruFavorite) init() ! {
	x.per_page = 50
}

fn (mut x RealbooruFavorite) items() ! {
	booru.items(mut x)!
}

fn (mut x RealbooruFavorite) metadata() !Value {
	return value.dict({
		'favorite_id': v(text.parse_int(x.group(0)))
	})
}

fn (mut x RealbooruFavorite) posts(emit Emit) ! {
	x.pagination(value.dict({
		'page': v('favorites')
		's':    v('view')
		'id':   v(x.group(0))
	}), '" id="p', '"', emit)!
}

struct RealbooruPool {
	Realbooru
mut:
	post_ids []string
}

fn (mut x RealbooruPool) items() ! {
	booru.items(mut x)!
}

fn (mut x RealbooruPool) metadata() !Value {
	pool_id := x.group(0)
	url := '${x.root}/index.php?page=pool&s=show&id=${pool_id}'
	page := x.request(url)!.text()

	name, pos := text.extract(page, '<h4>Pool: ', '</h4>')
	if pos == 0 {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}
	x.post_ids = text.extract_iter(page, 'class="thumb" id="p', '"', pos)

	return value.dict({
		'pool':      v(text.parse_int(pool_id))
		'pool_name': v(text.unescape(name))
	})
}

fn (mut x RealbooruPool) posts(emit Emit) ! {
	for post_id in x.post_ids#[x.page_start..] {
		emit(x.parse_post(post_id)!)!
	}
}

struct RealbooruPost {
	Realbooru
}

fn (mut x RealbooruPost) items() ! {
	booru.items(mut x)!
}

fn (mut x RealbooruPost) posts(emit Emit) ! {
	emit(x.parse_post(x.group(0))!)!
}
