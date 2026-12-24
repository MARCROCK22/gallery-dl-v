// Copyright 2018-2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://piczel.tv/
module piczel

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?piczel\.tv'

// site is what the classes have in common.
const site = Class{
	category:      'piczel'
	directory_fmt: ['{category}', '{user[username]}']
	filename_fmt:  '{category}_{id}_{title}_{num:>02}.{extension}'
	archive_fmt:   '{id}_{num}'
	root:          'https://piczel.tv'
}

pub const classes = [
	Class{
		...site
		name:        'PiczelUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/gallery/([^/?#]+)/?\$'
		example:     'https://piczel.tv/gallery/USER'
		new:         fn () Site {
			return &User{}
		}
	},
	Class{
		...site
		name:          'PiczelFolderExtractor'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{user[username]}', '{folder[name]}']
		archive_fmt:   'f{folder[id]}_{id}_{num}'
		pattern:       base_pattern + r'/gallery/(?!image/)[^/?#]+/(\d+)'
		example:       'https://piczel.tv/gallery/USER/12345'
		new:           fn () Site {
			return &Folder{}
		}
	},
	Class{
		...site
		name:        'PiczelImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/gallery/image/(\d+)'
		example:     'https://piczel.tv/gallery/image/12345'
		new:         fn () Site {
			return &Image{}
		}
	},
]

const root_api = 'https://piczel.tv'

// Piczel is the base of the piczel extractors.
struct Piczel {
	extractor.Extractor
}

// post_items sends the images of a post: the loop of upstream's items().
fn (mut x Piczel) post_items(post Value) ! {
	tags := new_list()
	for tag in post.at('tags')!.iter()! {
		title := tag.at('title')!
		if title.truthy() {
			tags.push(title)
		}
	}
	post.set('tags', tags)
	post.set('date', dt.parse_iso(post.at('created_at')!))

	if post.at('multi')!.truthy() {
		images := post.at('images')!
		post.delete('images')
		post.set('count', images.len())
		x.yield_directory(post)!
		for num, image in images.iter()! {
			post.set('num', num)
			image.delete('id')
			post.update(image)
			x.image(post)!
		}
	} else {
		post.set('count', 1)
		x.yield_directory(post)!
		post.set('num', 0)
		x.image(post)!
	}
}

fn (mut x Piczel) image(post Value) ! {
	url := post.at('image', 'url')!.str()
	x.yield_url(url, text.nameext_from_url(url, post))!
}

// pagination_items is items() for the posts of upstream's _pagination().
fn (mut x Piczel) pagination_items(url string) ! {
	params := value.dict({
		'page': v(1)
	})

	for {
		data := x.request_json(url, params: params)!

		for post in data.at('data')!.iter()! {
			x.post_items(post)!
		}

		params.set('page', data.at('meta', 'next_page')!)
		if !params.get('page').truthy() {
			return
		}
	}
}

// User is for all images from a user's gallery
struct User {
	Piczel
}

fn (mut x User) items() ! {
	x.pagination_items('${root_api}/api/users/${x.group(0)}/gallery')!
}

// Folder is for images inside a user's folder
struct Folder {
	Piczel
}

fn (mut x Folder) items() ! {
	x.pagination_items('${root_api}/api/gallery/folder/${x.group(0)}')!
}

// Image is for individual images
struct Image {
	Piczel
}

fn (mut x Image) items() ! {
	x.post_items(x.request_json('${root_api}/api/gallery/${x.group(0)}')!)!
}
