// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for http://blog.livedoor.jp/
module livedoor

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

// site is what the classes have in common.
const site = Class{
	category:      'livedoor'
	directory_fmt: ['{category}', '{post[user]}']
	filename_fmt:  '{post[id]}_{post[title]}_{num:>02}.{extension}'
	archive_fmt:   '{post[id]}_{hash}'
	root:          'http://blog.livedoor.jp'
}

pub const classes = [
	Class{
		...site
		name:        'LivedoorBlogExtractor'
		subcategory: 'blog'
		pattern:     r'(?:https?://)?(blog\.livedoor\.jp/(\w+)|(\w+)\.livedoor\.(?:blog|jp))/?($|\?|#)'
		example:     'http://blog.livedoor.jp/USER/'
		new:         fn () Site {
			return &LivedoorBlog{}
		}
	},
	Class{
		...site
		name:        'LivedoorPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?(blog\.livedoor\.jp/(\w+)|(\w+)\.livedoor\.(?:blog|jp))/archives/(\d+)\.html'
		example:     'http://blog.livedoor.jp/USER/archives/12345.html'
		new:         fn () Site {
			return &LivedoorPost{}
		}
	},
]

// Livedoor is the base of the livedoor extractors.
struct Livedoor {
	extractor.Extractor
mut:
	user string
}

fn (mut x Livedoor) setup() ! {
	if x.has_group(2) {
		x.root = 'https://' + x.group(0)
		x.user = x.group(2)
	} else {
		x.root = 'http://' + x.group(0)
		x.user = x.group(1)
	}
}

// LivedoorSite is a site whose items() is post_items().
interface LivedoorSite {
	Site
mut:
	// posts emits the post objects.
	posts(emit Emit) !
}

// post_items is upstream's LivedoorExtractor.items().
fn post_items(mut s LivedoorSite) ! {
	mut x := s.base()
	s.posts(fn [mut x] (post Value) ! {
		images := post_images(x.root, post)
		if images.len > 0 {
			x.yield_directory(value.dict({
				'post': post
			}))!
			for image in images {
				x.yield_url(image.at('url')!.str(), image)!
			}
		}
	})!
}

fn (mut x Livedoor) extract_post(url string) !Value {
	mut extr := text.extract_from(x.request(url)!.text())
	data := extr.get('<rdf:RDF', '</rdf:RDF>')
	body := extr.get('class="article-body-inner">', 'class="article-footer">')
	return x.load(data, body)
}

fn (x &Livedoor) load(data string, body string) Value {
	mut extr := text.extract_from(data)
	tags := text.extr(body, 'class="article-tags">', '</dl>')
	about := extr.get('rdf:about="', '"')

	post := new_dict()
	post.set('id', text.parse_int(about.all_after_last('/').all_before('.')))
	post.set('title', text.unescape(extr.get('dc:title="', '"')))
	category, _, subcategory := text.partition(extr.get('dc:subject="', '"'), ',')
	// V bug: https://github.com/vlang/v/issues/35907
	post.set('categories', [v(category), v(subcategory)])
	post.set('description', extr.get('dc:description="', '"'))
	post.set('date', dt.parse_iso(extr.get('dc:date="', '"')))
	post.set('tags', text.split_html(tags)#[1..])
	post.set('user', x.user)
	post.set('body', body)
	return post
}

fn post_images(root string, post Value) []Value {
	mut imgs := []Value{}
	body := post.pop('body').str()

	for i, img in text.extract_iter(body, '<img ', '>') {
		src := text.extr(img, 'src="', '"')
		alt := text.extr(img, 'alt="', '"')

		if src == '' {
			continue
		}
		url := if src.contains('://livedoor.blogimg.jp/') {
			src.replace_once('http:', 'https:').replace('-s.', '.')
		} else {
			text.urljoin(root, src)
		}
		name, _, ext := text.rpartition(url.all_after_last('/'), '.')

		imgs << value.dict({
			'url':       v(url)
			'num':       v(i + 1)
			'hash':      v(name)
			'filename':  v(if alt != '' { alt } else { name })
			'extension': v(ext)
			'post':      post
		})
	}

	return imgs
}

// LivedoorBlog is for a user's blog on blog.livedoor.jp
struct LivedoorBlog {
	Livedoor
}

fn (mut x LivedoorBlog) items() ! {
	post_items(mut x)!
}

fn (mut x LivedoorBlog) posts(emit Emit) ! {
	response := x.request(x.root + '/')!
	page := response.text()

	if response.history.len > 0 || x.has_group(2) {
		x.posts_custom(page, emit)!
	} else {
		x.posts_default(page, emit)!
	}
}

fn (mut x LivedoorBlog) posts_default(first string, emit Emit) ! {
	mut page := first
	for {
		mut extr := text.extract_from(page)
		for {
			data := extr.get('<rdf:RDF', '</rdf:RDF>')
			if data == '' {
				break
			}
			body := extr.get('class="article-body-inner">', 'class="article-footer">')
			emit(x.load(data, body))!
		}
		url := extr.get('<a rel="next" href="', '"')
		if url == '' {
			break
		}
		page = x.request(url)!.text()
	}
}

fn (mut x LivedoorBlog) posts_custom(first string, emit Emit) ! {
	pattern := re.re(classes[1].pattern)
	mut page := first
	mut last := ''
	for {
		if pos := page.index('id="side') {
			page = page[..pos]
		}
		for m in pattern.finditer(page) {
			if last != m.group(0) {
				last = m.group(0)
				emit(x.extract_post(last)!)!
			}
		}
		url := text.extr(page, '<a rel="next" href="', '"')
		if url == '' {
			break
		}
		page = x.request(url)!.text()
	}
}

// LivedoorPost is for images from a blog post on blog.livedoor.jp
struct LivedoorPost {
	Livedoor
}

fn (mut x LivedoorPost) items() ! {
	post_items(mut x)!
}

fn (mut x LivedoorPost) posts(emit Emit) ! {
	url := '${x.root}/archives/${x.group(3)}.html'
	emit(x.extract_post(url)!)!
}
