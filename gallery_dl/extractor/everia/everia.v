// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://everia.club/
module everia

import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, new_dict, v }

const base_pattern = r'(?:https?://)?everia\.club'

// site is what the classes have in common.
const site = Class{
	category: 'everia'
	root:     'https://everia.club'
}

pub const classes = [
	Class{
		...site
		name:          'EveriaPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{title}']
		archive_fmt:   '{post_url}_{num}'
		pattern:       base_pattern + r'(/\d{4}/\d{2}/\d{2}/[^/?#]+)'
		example:       'https://everia.club/0000/00/00/TITLE'
		new:           fn () Site {
			return &Post{}
		}
	},
	Class{
		...site
		name:        'EveriaTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '(/tag/[^/?#]+)'
		example:     'https://everia.club/tag/TAG'
		new:         fn () Site {
			return &Everia{}
		}
	},
	Class{
		...site
		name:        'EveriaCategoryExtractor'
		subcategory: 'category'
		pattern:     base_pattern + '(/category/[^/?#]+)'
		example:     'https://everia.club/category/CATEGORY'
		new:         fn () Site {
			return &Everia{}
		}
	},
	Class{
		...site
		name:        'EveriaDateExtractor'
		subcategory: 'date'
		pattern:     base_pattern + r'(/\d{4}(?:/\d{2})?(?:/\d{2})?)(?:/page/\d+)?/?$'
		example:     'https://everia.club/0000/00/00'
		new:         fn () Site {
			return &Everia{}
		}
	},
	Class{
		...site
		name:        'EveriaSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/(?:page/\d+/)?\?s=([^&#]+)'
		example:     'https://everia.club/?s=SEARCH'
		new:         fn () Site {
			return &Search{}
		}
	},
]

const find_posts = re.re(r'thumbnail">\s*<a href="([^"]+)')
const find_images = re.re(r'<img .*?(?:lazy-)?src="([^"]+)')

// Everia is for the posts of a tag, a category, or a date.
struct Everia {
	extractor.Extractor
}

fn (mut x Everia) items() ! {
	x.queue_posts(x.group(0), value.none_)!
}

// queue_posts is EveriaExtractor.items(), with what posts() returns: self._pagination(path, params).
fn (mut x Everia) queue_posts(path string, params Value) ! {
	data := value.dict({
		'_extractor': v('EveriaPostExtractor')
	})
	mut pnum := 1

	for {
		url := if pnum == 1 { '${x.root}${path}/' } else { '${x.root}${path}/page/${pnum}/' }
		response := x.request(url, params: params, allow_redirects: false)!

		if response.status >= 300 {
			return
		}

		for post in find_posts.findall(response.text()) {
			x.yield_queue(post, data)!
		}
		pnum++
	}
}

struct Post {
	extractor.Extractor
}

fn (mut x Post) items() ! {
	url := x.root + x.group(0) + '/'
	mut page := x.request(url)!.text()

	data := new_dict()
	data.set('title', text.unescape(text.extr(page, 'itemprop="headline">', '</h')))
	data.set('tags', text.extract_iter(page, 'rel="tag">', '</a>'))
	data.set('post_url', text.unquote(url))
	data.set('post_category', text.capitalize(text.extr(page, 'post-in-category-', ' ')))
	x.yield_directory(data)!

	mut num := 0
	data.set('num', num)
	mut pages := text.extract_iter(text.extr(page, '<div class="page-links', '</div>'), 'href="',
		'"')
	for {
		content := text.extr(page, 'itemprop="text">', '</article')

		for quoted in find_images.findall(content) {
			num++
			data.set('num', num)
			image := text.unquote(quoted)
			x.yield_url(image, text.nameext_from_url(image, data))!
		}

		if pages.len == 0 {
			break
		}
		page = x.request(text.unescape(pages[0]))!.text()
		pages = pages[1..].clone()
	}
}

struct Search {
	Everia
}

fn (mut x Search) items() ! {
	x.queue_posts('', value.dict({
		's': v(x.group(0))
	}))!
}
