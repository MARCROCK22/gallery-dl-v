// Copyright 2026 Mike Fährmann & Instface
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://scatbooru.co.uk/
module scatbooru

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.extractor.gelbooru_v01
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?scatbooru\.co\.uk'

// site is what the classes have in common.
const site = Class{
	category:     'scatbooru'
	basecategory: 'gelbooru_v01'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	root:         'https://scatbooru.co.uk'
}

pub const classes = [
	Class{
		...site
		name:          'ScatbooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/\?page=post&s=list&tags=([^&#]+)'
		example:       'https://scatbooru.co.uk/?page=post&s=list&tags=TAG'
		new:           fn () Site {
			return &ScatbooruTag{}
		}
	},
	Class{
		...site
		name:          'ScatbooruFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'favorites', '{favorite_id}']
		archive_fmt:   'f_{favorite_id}_{id}'
		pattern:       base_pattern + r'/\?page=favorites&s=view&id=(\d+)'
		example:       'https://scatbooru.co.uk/?page=favorites&s=view&id=1'
		new:           fn () Site {
			return &ScatbooruFavorite{}
		}
	},
	Class{
		...site
		name:        'ScatbooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/\?page=post&s=view&id=(\d+)'
		example:     'https://scatbooru.co.uk/?page=post&s=view&id=12345'
		new:         fn () Site {
			return &ScatbooruPost{}
		}
	},
]

struct Scatbooru {
	gelbooru_v01.GelbooruV01
}

fn (mut x Scatbooru) parse_post(post_id string) !Value {
	url := '${x.root}/?page=post&s=view&id=${post_id}'
	mut extr := text.extract_from(x.request(url)!.text())

	post := new_dict()
	post.set('id', post_id)
	post.set('width', extr.get('>Size:&nbsp;', 'x'))
	post.set('height', extr.get('', ' ('))
	post.set('size', extr.get('', ')'))
	post.set('rating', gelbooru_v01.rating(extr.get('>Rating:&nbsp;', '<')))
	post.set('source', extr.get('>Source:&nbsp;<a href="', '"'))
	post.set('md5', extr.get('&tags=md5%3a', '"'))
	_, _, score := text.rpartition(extr.get('<a id="psc', '<'), '>')
	post.set('score', score)
	post.set('file_url', extr.get('<img alt="img" src="', '"'))
	post.set('date', dt.parse_iso(extr.get('>Posted on ', ' by ')))
	post.set('uploader', extr.get('">', '<'))
	post.set('tags', text.unescape(extr.get('id="tags" name="tags" cols="40" rows="5">', '<')))
	return post
}

struct ScatbooruTag {
	Scatbooru
mut:
	tags_ string
}

fn (mut x ScatbooruTag) items() ! {
	booru.items(mut x)!
}

fn (mut x ScatbooruTag) metadata() !Value {
	x.tags_ = x.group(-1)
	return value.dict({
		'search_tags': v(text.unquote(x.tags_.replace('+', ' ')))
	})
}

fn (mut x ScatbooruTag) posts(emit Emit) ! {
	url := '${x.root}/?page=post&s=list&tags=${x.tags_}&pid='
	gelbooru_v01.pagination(mut x, url, '"><a id="p', '"', emit)!
}

struct ScatbooruFavorite {
	Scatbooru
mut:
	favorite_id string
}

fn (mut x ScatbooruFavorite) init() ! {
	x.per_page = 50
}

fn (mut x ScatbooruFavorite) items() ! {
	booru.items(mut x)!
}

fn (mut x ScatbooruFavorite) metadata() !Value {
	x.favorite_id = x.group(-1)
	return value.dict({
		'favorite_id': v(text.parse_int(x.favorite_id))
	})
}

fn (mut x ScatbooruFavorite) posts(emit Emit) ! {
	url := '${x.root}/?page=favorites&s=view&id=${x.favorite_id}&pid='
	gelbooru_v01.pagination(mut x, url, 'posts[', ']', emit)!
}

struct ScatbooruPost {
	Scatbooru
}

fn (mut x ScatbooruPost) items() ! {
	booru.items(mut x)!
}

fn (mut x ScatbooruPost) posts(emit Emit) ! {
	emit(x.parse_post(x.group(-1))!)!
}
