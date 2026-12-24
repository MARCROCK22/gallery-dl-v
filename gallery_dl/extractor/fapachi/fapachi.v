// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fapachi.com/
module fapachi

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { new_dict, v }

// site is what the classes have in common.
const site = Class{
	category: 'fapachi'
	root:     'https://fapachi.com'
}

pub const classes = [
	Class{
		...site
		name:          'FapachiPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{user}']
		filename_fmt:  '{user}_{id}.{extension}'
		archive_fmt:   '{user}_{id}'
		pattern:       r'(?:https?://)?(?:www\.)?fapachi\.com/(?!search/)([^/?#]+)/media/(\d+)'
		example:       'https://fapachi.com/MODEL/media/12345'
		new:           fn () Site {
			return &Post{}
		}
	},
	Class{
		...site
		name:        'FapachiUserExtractor'
		subcategory: 'user'
		pattern:     r'(?:https?://)?(?:www\.)?fapachi\.com/(?!search(?:/|$))([^/?#]+)(?:/page/(\d+))?$'
		example:     'https://fapachi.com/MODEL'
		new:         fn () Site {
			return &User{}
		}
	},
]

// Post is for individual posts on fapachi.com
struct Post {
	extractor.Extractor
}

fn (mut x Post) items() ! {
	user, id := x.group(0), x.group(1)
	data := new_dict()
	data.set('user', user)
	data.set('id', id)

	page := x.request('${x.root}/${user}/media/${id}')!.text()
	pos := page.index('class="media-img') or {
		return value.new_error('ValueError', 'substring not found')
	}
	url := x.root + text.extract_value(page[pos..], 'data-src="', '"').to_str()!
	x.yield_directory(data)!
	x.yield_url(url, text.nameext_from_url(url, data))!
}

// User is for all posts from a fapachi user
struct User {
	extractor.Extractor
mut:
	num i64
}

fn (mut x User) setup() ! {
	x.num = text.parse_int(x.group(1), 1)
}

fn (mut x User) items() ! {
	data := value.dict({
		'_extractor': v('FapachiPostExtractor')
	})
	for {
		page := x.request('${x.root}/${x.group(0)}/page/${x.num}')!.text()
		for post in text.extract_iter(page, 'model-media-prew">', '>') {
			path := text.extr(post, '<a href="', '"')
			if path != '' {
				x.yield_queue(x.root + path, data)!
			}
		}

		if !page.contains('">Next page</a>') {
			return
		}
		x.num++
	}
}
