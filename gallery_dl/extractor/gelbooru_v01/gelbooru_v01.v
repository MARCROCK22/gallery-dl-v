// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Gelbooru Beta 0.1.11 sites
module gelbooru_v01

import gallery_dl.dt
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.extractor.booru
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const family = extractor.new_family('gelbooru_v01', [
	Instance{
		category: 'thecollection'
		root:     'https://the-collection.booru.org'
		pattern:  r'the-collection\.booru\.org'
	},
	Instance{
		category: 'illusioncardsbooru'
		root:     'https://illusioncards.booru.org'
		pattern:  r'illusioncards\.booru\.org'
	},
	Instance{
		category: 'allgirlbooru'
		root:     'https://allgirl.booru.org'
		pattern:  r'allgirl\.booru\.org'
	},
	Instance{
		category: 'drawfriends'
		root:     'https://drawfriends.booru.org'
		pattern:  r'drawfriends\.booru\.org'
	},
	Instance{
		category: 'vidyart2'
		root:     'https://vidyart2.booru.org'
		pattern:  r'vidyart2\.booru\.org'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'gelbooru_v01'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'GelbooruV01TagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'/index\.php\?page=post&s=list&tags=([^&#]+)'
		example:       'https://allgirl.booru.org/index.php?page=post&s=list&tags=TAG'
		new:           fn () Site {
			return &GelbooruV01Tag{}
		}
	},
	Class{
		...site
		name:          'GelbooruV01FavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'favorites', '{favorite_id}']
		archive_fmt:   'f_{favorite_id}_{id}'
		pattern:       r'/index\.php\?page=favorites&s=view&id=(\d+)'
		example:       'https://allgirl.booru.org/index.php?page=favorites&s=view&id=1'
		new:           fn () Site {
			return &GelbooruV01Favorite{}
		}
	},
	Class{
		...site
		name:        'GelbooruV01PostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     r'/index\.php\?page=post&s=view&id=(\d+)'
		example:     'https://allgirl.booru.org/index.php?page=post&s=view&id=12345'
		new:         fn () Site {
			return &GelbooruV01Post{}
		}
	},
]

// GelbooruV01Site is a site whose posts() calls pagination().
pub interface GelbooruV01Site {
	Site
mut:
	page_start int
	per_page   int
	parse_post(post_id string) !Value
}

pub struct GelbooruV01 {
	booru.BooruExtractor
}

pub fn (mut x GelbooruV01) init() ! {
	x.per_page = 20
}

pub fn (mut x GelbooruV01) parse_post(post_id string) !Value {
	url := '${x.root}/index.php?page=post&s=view&id=${post_id}'
	mut extr := text.extract_from(x.request(url)!.text())

	post := new_dict()
	post.set('id', post_id)
	post.set('created_at', extr.get('Posted: ', ' <'))
	post.set('uploader', extr.get('By: ', ' <'))
	post.set('width', extr.get('Size: ', 'x'))
	post.set('height', extr.get('', ' <'))
	post.set('source', extr.get('Source: ', ' <'))
	post.set('rating', rating(extr.get('Rating: ', '<')))
	post.set('score', extr.get('Score: ', ' <'))
	file_url := extr.get('<img alt="img" src="', '"')
	post.set('file_url', file_url)
	post.set('tags', text.unescape(extr.get('id="tags" name="tags" cols="40" rows="5">', '<')))

	_, _, name := text.rpartition(file_url, '/')
	post.set('md5', name.all_before('.'))
	post.set('date', dt.parse_iso(post.get('created_at')))

	return post
}

// rating is the first letter of the name of a rating.
pub fn rating(name string) string {
	return if name == '' { '?' } else { text.lower(value.slice(name, 0, 1)) }
}

pub fn (mut x GelbooruV01) skip_files(num int) !int {
	x.page_start += num
	return num
}

// pagination emits the posts of all pages whose URL is `url` and a number.
pub fn pagination(mut s GelbooruV01Site, url string, begin string, end string, emit Emit) ! {
	mut x := s.base()
	mut pid := s.page_start

	for {
		page := x.request(url + pid.str())!.text()

		mut cnt := 0
		for post_id in text.extract_iter(page, begin, end) {
			emit(s.parse_post(post_id)!)!
			cnt++
		}

		if cnt < s.per_page {
			return
		}
		pid += s.per_page
	}
}

struct GelbooruV01Tag {
	GelbooruV01
mut:
	tags_ string
}

fn (mut x GelbooruV01Tag) items() ! {
	booru.items(mut x)!
}

fn (mut x GelbooruV01Tag) metadata() !Value {
	x.tags_ = x.group(-1)
	return value.dict({
		'search_tags': v(text.unquote(x.tags_.replace('+', ' ')))
	})
}

fn (mut x GelbooruV01Tag) posts(emit Emit) ! {
	url := '${x.root}/index.php?page=post&s=list&tags=${x.tags_}&pid='
	pagination(mut x, url, 'class="thumb"><a id="p', '"', emit)!
}

struct GelbooruV01Favorite {
	GelbooruV01
mut:
	favorite_id string
}

fn (mut x GelbooruV01Favorite) init() ! {
	x.per_page = 50
}

fn (mut x GelbooruV01Favorite) items() ! {
	booru.items(mut x)!
}

fn (mut x GelbooruV01Favorite) metadata() !Value {
	x.favorite_id = x.group(-1)
	return value.dict({
		'favorite_id': v(text.parse_int(x.favorite_id))
	})
}

fn (mut x GelbooruV01Favorite) posts(emit Emit) ! {
	url := '${x.root}/index.php?page=favorites&s=view&id=${x.favorite_id}&pid='
	pagination(mut x, url, 'posts[', ']', emit)!
}

struct GelbooruV01Post {
	GelbooruV01
}

fn (mut x GelbooruV01Post) items() ! {
	booru.items(mut x)!
}

fn (mut x GelbooruV01Post) posts(emit Emit) ! {
	emit(x.parse_post(x.group(-1))!)!
}
