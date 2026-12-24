// Copyright 2023-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Shimmie2 instances
module shimmie2

import gallery_dl.expr
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, dict, v }

const family = extractor.new_family('shimmie2', [
	Instance{
		category: 'rule34hentai'
		root:     'https://rule34hentai.net'
		pattern:  r'rule34hentai\.net'
	},
	Instance{
		category: 'vidyapics'
		root:     'https://vidya.pics'
		pattern:  r'vidya\.pics'
	},
	Instance{
		category: 'nozrip'
		root:     'https://noz.rip/booru'
		pattern:  r'noz\.rip/booru'
	},
	Instance{
		category: 'thecollectionS'
		root:     'https://co.llection.pics'
		pattern:  r'co\.llection\.pics'
	},
	Instance{
		category: 'prequelfanart'
		root:     'https://www.prequeladventure.com/fanartbooru'
		pattern:  r'(?:www\.)?prequeladventure\.com/fanartbooru'
	},
	Instance{
		category: 'candybooru'
		root:     'https://www.bittersweetcandybowl.com/candybooru'
		pattern:  r'(?:www\.)?bittersweetcandybowl\.com/candybooru'
		info:     dict({
			'quote': v("'")
		})
	},
])

// base_pattern is what follows the domain in the patterns of all classes.
const base_pattern = r'/(?:index\.php\?q=/?)?'

// site is what the classes have in common.
const site = Class{
	basecategory: 'shimmie2'
	filename_fmt: '{category}_{id}{md5:?_//}.{extension}'
	archive_fmt:  '{id}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'Shimmie2TagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + r'post/list/([^/?#]+)(?:/(\d+))?'
		example:       'https://vidya.pics/post/list/TAG/1'
		new:           fn () Site {
			return &Shimmie2Tag{}
		}
	},
	Class{
		...site
		name:        'Shimmie2PostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'post/view/(\d+)'
		example:     'https://vidya.pics/post/view/12345'
		new:         fn () Site {
			return &Shimmie2Post{}
		}
	},
]

// Shimmie2Site is a site whose items() is items().
interface Shimmie2Site {
	Site
mut:
	// metadata returns general metadata.
	metadata() !Value
	// posts emits the data of all relevant posts.
	posts(emit Emit) !
}

// Shimmie2 is the base of the shimmie2 extractors.
struct Shimmie2 {
	extractor.Extractor
mut:
	file_url_fmt string = '{}/_images/{}/{}%20-%20{}.{}'
	quote        string
}

fn (mut x Shimmie2) init() ! {
	cookies := x.config_instance('cookies')
	if cookies.truthy() {
		_, _, domain := text.rpartition(x.root, '/')
		x.cookies_update(cookies, domain)
	}

	file_url := x.config_instance('file_url')
	if file_url.truthy() {
		x.file_url_fmt = file_url.str()
	}
	quote := x.config_instance('quote')
	if quote.truthy() {
		x.quote = quote.str()
	}
}

fn items(mut s Shimmie2Site) ! {
	mut x := s.base()
	data := s.metadata()!

	s.posts(fn [mut x, data] (post Value) ! {
		post.set('id', text.parse_int(post.get('id')))
		post.set('width', text.parse_int(post.get('width')))
		post.set('height', text.parse_int(post.get('height')))
		post.set('tags', text.unquote(post.get('tags').s))
		post.update(data)

		url := post.get('file_url').s
		if url.contains('/index.php?') {
			filename, _, extension := text.rpartition(url.all_after_last('/'), '.')
			post.set('filename', filename)
			post.set('extension', extension)
		} else {
			text.nameext_from_url(url, post)
		}

		x.yield_directory(post)!
		x.yield_url(url, post)!
	})!
}

fn (mut x Shimmie2) metadata() !Value {
	return value.none_
}

// quote_type returns the quoting character used in 'page' (' or ").
fn (x &Shimmie2) quote_type(page string) string {
	if x.quote != '' {
		return x.quote
	}
	pos := page.index('<link rel=') or { return "'" }
	quote := page#[pos + 10..pos + 11]
	return if quote != '' { quote } else { "'" }
}

// Shimmie2Tag is the extractor for shimmie2 posts by tag search.
struct Shimmie2Tag {
	Shimmie2
mut:
	tags_ string
}

fn (mut x Shimmie2Tag) items() ! {
	items(mut x)!
}

fn (mut x Shimmie2Tag) metadata() !Value {
	x.tags_ = text.unquote(x.group(-2))
	return dict({
		'search_tags': v(x.tags_)
	})
}

fn (mut x Shimmie2Tag) posts(emit Emit) ! {
	mut pnum := text.parse_int(x.group(-1), 1)

	mut init := true
	mut mime := ''
	mut quote := ''
	mut quote_alt := ''
	mut has_mime, mut has_pid := false, false

	for {
		url := '${x.root}/post/list/${x.tags_}/${pnum}'
		page := x.request(url)!.text()
		mut extr := text.extract_from(page)

		if init {
			init = false
			quote = x.quote_type(page)
			quote_alt = if quote == '"' { "'" } else { '"' }
			has_mime = page.contains(' data-mime=')
			has_pid = page.contains(' data-post-id=')
		}

		for {
			if has_mime {
				mime = extr.get(' data-mime=' + quote, quote)
			}
			pid := if has_pid {
				extr.get(' data-post-id=' + quote, quote)
			} else {
				extr.get('/post/view/', quote)
			}

			if pid == '' {
				break
			}

			data := extr.get('title=' + quote, quote).split(' // ')
			tags := data[0]

			mut width, mut height := v(0), v(0)
			mut size := ''
			if data.len > 2 {
				w, _, h := text.partition(data[1], 'x')
				width, height = v(w), v(h)
				size = data[2]
			}

			md5 := extr.get('/_thumbs/', '/')

			emit(dict({
				'file_url': v(expr.str_format(x.file_url_fmt, [
					v(x.root),
					v(md5),
					v(pid),
					v(text.quote(tags)),
					v(if mime != '' { mime.all_after_last('/') } else { 'jpg' }),
				], value.new_dict())!)
				'id':       v(pid)
				'md5':      v(md5)
				'tags':     v(tags)
				'width':    width
				'height':   height
				'size':     v(text.parse_bytes(value.slice(size, 0, -1)))
			}))!
		}

		pnum++
		if extr.get('/${pnum}${quote}>Next</', '>') == ''
			&& extr.get('/${pnum}${quote_alt}>Next</', '>') == ''
			&& extr.get('/${pnum}${quote}>${pnum}</', '>') == '' {
			return
		}
	}
}

// Shimmie2Post is the extractor for single shimmie2 posts.
struct Shimmie2Post {
	Shimmie2
}

fn (mut x Shimmie2Post) items() ! {
	items(mut x)!
}

fn (mut x Shimmie2Post) posts(emit Emit) ! {
	post_id := x.group(-1)
	root := x.root
	base := if pos := text.index(root, '/', 8) { root[..pos] } else { root }

	url := '${root}/post/view/${post_id}'
	page := x.request(url)!.text()
	mut extr := text.extract_from(page)
	qt := x.quote_type(page)

	tags, _, _ := text.partition(extr.get(': ', '<'), ' - ')
	mut md5 := extr.get('/_thumbs/', '/')
	mut file := extr.get('id=${qt}main_image${qt}', '>')
	if file == '' {
		file = extr.get('<source ', '>')
	}
	source := text.extr(extr.get('>Source Link<', '</tr>'), 'href=' + qt, qt)
	parent_id := text.parse_int_opt(text.remove_html(extr.get('Parent</th>', '</tr>')))
	rating := text.remove_html(extr.get('>Rating</th>', '</tr>'))
	_, _, size := text.rpartition(extr.get('>Info</th>', 'B</'), ' // ')

	mut file_url := text.extr(file, 'src=' + qt, qt).trim_left('.')
	if !file_url.starts_with('http') {
		file_url = base + file_url
	}

	if md5 == '' {
		md5 = text.extr(file_url, '/_images/', '/')
	}

	emit(dict({
		'id':        v(post_id)
		'tags':      v(tags.trim_right(')'))
		'md5':       v(md5)
		'source':    v(source)
		'parent_id': if id := parent_id { v(id) } else { value.none_ }
		'rating':    v(rating)
		'size':      v(text.parse_bytes(size))
		'file_url':  v(file_url)
		'width':     v(text.extr(file, 'data-width=' + qt, qt))
		'height':    v(text.extr(file, 'data-height=' + qt, qt).all_before(' '))
	}))!
}
