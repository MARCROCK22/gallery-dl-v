// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.tistory.com/
module tistory

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { v }

const base_pattern = r'(?:https?://)?(?!www\.)([\w-]+)\.tistory\.com'

// site is what the classes have in common.
const site = Class{
	category: 'tistory'
	root:     'https://www.tistory.com'
}

pub const classes = [
	Class{
		...site
		name:        'TistoryBlogExtractor'
		subcategory: 'blog'
		pattern:     base_pattern + r'/(?:$|\?|#)'
		example:     'https://USER.tistory.com/'
		new:         fn () Site {
			return &TistoryBlog{}
		}
	},
	Class{
		...site
		name:          'TistoryArticleExtractor'
		subcategory:   'article'
		directory_fmt: ['{category}', '{blog}', '{date:%Y-%m-%d}{id:? //} {title}']
		filename_fmt:  '{num:>02} {filename}.{extension}'
		archive_fmt:   '{txid}/{num}'
		pattern:       base_pattern + r'/(\d+|entry/[^/?#]+)'
		example:       'https://USER.tistory.com/12345'
		new:           fn () Site {
			return &TistoryArticle{}
		}
	},
	Class{
		...site
		name:        'TistoryDirectLinkExtractor'
		subcategory: 'direct-link'
		pattern:     r'(?:https?://)?(?:cfile\d+\.\w+\.(?:tistory\.com|daum\.net)/(?:original|image|attach|media)|t\d+\.daumcdn\.net/cfile/tistory)/\w+'
		example:     'http://cfile1.uf.tistory.com/original/0246813579ACEBDF'
		new:         fn () Site {
			return &TistoryDirectLink{}
		}
	},
]

struct TistoryBlog {
	extractor.Extractor
}

fn (mut x TistoryBlog) items() ! {
	data := value.dict({
		'_extractor': v('TistoryArticleExtractor')
	})
	root := 'https://${x.group(0)}.tistory.com'
	mut pnum := 1

	for {
		page := x.request('${root}/?page=${pnum}')!.text()

		mut posts := text.extract_iter(page, 'class="post-item"', '</')
		if posts.len == 0 {
			posts = text.extract_iter(page, '<article class=', '</')
		}
		if posts.len == 0 {
			break
		}
		for post in posts {
			x.yield_queue(root + text.extr(post, 'href="', '"'), data)!
		}

		pnum++
	}
}

struct TistoryArticle {
	extractor.Extractor
}

fn (mut x TistoryArticle) items() ! {
	user, path := x.group(0), x.group(1)
	page := x.request('https://${user}.tistory.com/${path}')!.text()
	mut extr := text.extract_from(page)

	article := value.dict({
		'id':          v(text.parse_int(path))
		'blog':        v(text.unquote(user))
		'blog_id':     v(extr.get('"BLOG":{"id":', ','))
		'url':         v(text.unescape(extr.get('property="og:url" content="', '"')))
		'author':      v(text.unescape(extr.get('property="og.article.author" content="', '"')))
		'title':       v(text.unescape(extr.get('property="og:title" content="', '"')))
		'description': v(text.unescape(extr.get('property="og:description" content="', '"')))
		'cover':       v(text.unescape(extr.get('property="og:image" content="', '"')))
		'section':     v(text.unescape(extr.get('property="article:section" content="', '"')))
		'txid':        v(extr.get('property="article:txid" content="', '"'))
		'date':        v(dt.parse_iso(extr.get('property="article:published_time" content="', '"')))
	})

	page_article := extr.get('="container"', '<!-- PostListinCategory')
	tags := value.new_list()
	for i, tag in text.split_html(extr.get('class="tags">', '</div>')) {
		if i % 2 == 1 {
			tags.push(tag)
		}
	}
	article.set('tags', tags)

	images := text.extract_iter(page_article, '<img ', '>')
	article.set('count', images.len)
	x.yield_directory(article)!
	for i, img in images {
		url := text.unescape(text.extr(img, 'src="', '"'))
		file := value.dict({
			'file_url': v(url)
			'width':    v(size(img, 'width'))
			'height':   v(size(img, 'height'))
		})
		name := text.extr(img, 'data-filename="', '"')
		if name !in ['blob', 'img', ''] {
			text.nameext_from_name(text.unescape(name), file)
			if file.get('extension').str() == '' {
				file.set('extension', text.ext_from_url(url))
			}
		} else {
			text.nameext_from_url(url, file)
		}

		article.set('num', i + 1)
		file.update(article)
		x.yield_url(url, file)!
	}
}

// size gets the original width or height of an image, or else the one on the page.
fn size(img string, name string) i64 {
	origin := text.extr(img, 'data-origin-${name}="', '"')
	return text.parse_int(if origin != '' { origin } else { text.extr(img, '${name}="', '"') })
}

struct TistoryDirectLink {
	extractor.Extractor
}

fn (mut x TistoryDirectLink) items() ! {
	url := text.ensure_http_scheme(x.url, 'http://')
	data := text.nameext_from_url(url)

	if data.get('extension').str() == '' {
		data.set('extension', 'jpg') // guess extension
	}

	x.yield_directory(data)!
	x.yield_url(url, data)!
}
