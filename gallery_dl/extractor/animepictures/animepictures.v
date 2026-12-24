// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://anime-pictures.net/
module animepictures

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?anime\-pictures\.net'

// site is what the classes have in common.
const site = Class{
	category:          'animepictures'
	basecategory:      'booru'
	filename_fmt:      '{category}_{id}_{md5}.{extension}'
	root:              'https://anime-pictures.net'
	request_interval:  '1.0'
	download_interval: '5.0'
}

pub const classes = [
	Class{
		...site
		name:        'AnimepicturesPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/posts/(\d+)'
		example:     'https://anime-pictures.net/posts/12345'
		new:         fn () Site {
			return &AnimepicturesPost{}
		}
	},
	Class{
		...site
		name:          'AnimepicturesFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'Favorites', '{favorite_id}']
		archive_fmt:   'f_{favorite_id}_{id}'
		pattern:       base_pattern + r'/posts\?(favorite_by=[^#]+)'
		example:       'https://anime-pictures.net/posts?favorite_by=12345'
		new:           fn () Site {
			return &AnimepicturesFavorite{}
		}
	},
	Class{
		...site
		name:          'AnimepicturesTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/posts\?([^#]+)'
		example:       'https://anime-pictures.net/posts?search_tag=TAG'
		new:           fn () Site {
			return &AnimepicturesTag{}
		}
	},
	Class{
		...site
		name:          'AnimepicturesStarsExtractor'
		subcategory:   'stars'
		directory_fmt: ['{category}', 'Stars']
		archive_fmt:   's_{id}'
		pattern:       base_pattern + r'/stars(?:\?([^#]+))?'
		example:       'https://anime-pictures.net/stars'
		new:           fn () Site {
			return &AnimepicturesStars{}
		}
	},
]

const root_api = 'https://api.anime-pictures.net/api'

const tag_types = {
	'1': 'character'
	'2': 'reference'
	'3': 'copyright'
	'4': 'author'
	'5': ''
	'6': 'copyright_other'
	'7': 'object'
}

struct Animepictures {
	booru.BooruExtractor
}

fn (mut x Animepictures) init() ! {
	x.per_page = 80
	x.cookies.set('kira', '2', '.anime-pictures.net')
}

fn (mut x Animepictures) file_url(post Value) !Value {
	md5 := post.at('md5')!
	if !md5.is_str() {
		return value.new_error('TypeError', "'${md5.type_name()}' object is not subscriptable")
	}
	return v('https://oimages.anime-pictures.net/${value.slice(md5.s, 0, 3)}/${md5}${post.at('ext')!}')
}

fn (mut x Animepictures) prepare(post Value) ! {
	post.set('date', dt.parse_iso(post.at('datetime')!))
}

fn (mut x Animepictures) tags(post Value, page string) ! {
	if !post.has('tags') {
		data := x.request_json('${root_api}/v3/posts/${post.at('id')!}')!
		data.delete('post')
		post.update(data)
	}

	tags := new_dict()
	for entry in post.at('tags')!.iter()! {
		tag := entry.at('tag')!
		tags.setdefault(tag.at('type')!.repr(), new_list()).push(tag.at('tag')!)
	}
	for typ, values in tags.items() {
		name := tag_types[typ] or { return value.new_error('KeyError', typ) }
		post.set('tags_' + name, values)
	}
}

fn (mut x Animepictures) pagination(url string, params Value, emit Emit) ! {
	mut page := text.parse_int(params.get('page'), i64(x.page_start))
	params.set('page', page)

	for {
		data := x.request_json(url, params: params)!

		for post in data.at('posts')!.iter()! {
			emit(post)!
		}

		if v(page).compare(data.at('max_pages')!)! >= 0 {
			break
		}
		page++
		params.set('page', page)
	}
}

fn (mut x Animepictures) pagination_scores(url string, params Value, emit Emit) ! {
	mut offset := i64(x.page_start * x.per_page)
	if params.has('offset') {
		offset = text.parse_int(params.get('offset'))
	} else if params.has('page') {
		offset = text.parse_int(params.pop('page')) * x.per_page
	}
	params.set('offset', offset)
	params.setdefault('limit', x.per_page)

	for {
		data := x.request_json(url, params: params)!

		scores := data.at('scores')!
		for score in scores.iter()! {
			post := score.at('post')!
			score.delete('post')
			post.update(score)
			emit(post)!
		}

		limit := data.at('limit')!
		if v(scores.len()).compare(limit)! < 0 {
			break
		}
		offset += limit.int()
		params.set('offset', offset)
	}
}

struct AnimepicturesPost {
	Animepictures
}

fn (mut x AnimepicturesPost) items() ! {
	booru.items(mut x)!
}

fn (mut x AnimepicturesPost) posts(emit Emit) ! {
	url := '${root_api}/v3/posts/${x.group(0)}'
	data := x.request_json(url)!
	post := data.at('post')!
	data.delete('post')
	post.update(data)
	emit(post)!
}

struct AnimepicturesFavorite {
	Animepictures
}

fn (mut x AnimepicturesFavorite) items() ! {
	booru.items(mut x)!
}

fn (mut x AnimepicturesFavorite) posts(emit Emit) ! {
	url := root_api + '/v3/posts'
	params := text.parse_query(x.group(0))
	x.kwdict.set('favorite_id', params.at('favorite_by')!)
	x.kwdict.set('favorite_folder', params.get_or('favorite_folder', ''))
	x.pagination(url, params, emit)!
}

struct AnimepicturesTag {
	Animepictures
}

fn (mut x AnimepicturesTag) items() ! {
	booru.items(mut x)!
}

fn (mut x AnimepicturesTag) posts(emit Emit) ! {
	url := root_api + '/v3/posts'
	params := text.parse_query(x.group(0))
	x.kwdict.set('search_tags', params.get_or('search_tag', ''))
	x.pagination(url, params, emit)!
}

struct AnimepicturesStars {
	Animepictures
}

fn (mut x AnimepicturesStars) init() ! {
	x.Animepictures.init()!
	x.per_page = 50
}

fn (mut x AnimepicturesStars) items() ! {
	booru.items(mut x)!
}

fn (mut x AnimepicturesStars) posts(emit Emit) ! {
	url := root_api + '/v3/scores'
	params := text.parse_query(x.group(0))
	x.pagination_scores(url, params, emit)!
}
