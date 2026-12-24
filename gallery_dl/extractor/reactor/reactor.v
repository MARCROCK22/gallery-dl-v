// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Generic extractors for *reactor sites
module reactor

import gallery_dl.dt
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, v }

const family = extractor.new_family('reactor', [
	Instance{
		category: 'reactor'
		root:     'http://reactor.cc'
		pattern:  r'(?:[^/.]+\.)?reactor\.cc'
	},
	Instance{
		category: 'pornreactor'
		root:     'http://pornreactor.cc'
		pattern:  r'(?:www\.)?(?:pornreactor\.cc|fapreactor.com)'
	},
	Instance{
		category: 'thatpervert'
		root:     'http://thatpervert.com'
		pattern:  r'thatpervert\.com'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:     'reactor'
	filename_fmt:     '{post_id}_{num:>02}{title[:100]:?_//}.{extension}'
	request_interval: '3.0-6.0'
	family:           family
}

pub const classes = [
	Class{
		...site
		name:          'ReactorTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   '{search_tags}_{post_id}_{num}'
		pattern:       '/tag/([^/?#]+)(?:/[^/?#]+)?'
		example:       'http://reactor.cc/tag/TAG'
		new:           fn () Site {
			return &ReactorTag{}
		}
	},
	Class{
		...site
		name:          'ReactorSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'search', '{search_tags}']
		archive_fmt:   's_{search_tags}_{post_id}_{num}'
		pattern:       r'/search(?:/|\?q=)([^/?#]+)'
		example:       'http://reactor.cc/search?q=QUERY'
		new:           fn () Site {
			return &ReactorSearch{}
		}
	},
	Class{
		...site
		name:          'ReactorUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', 'user', '{user}']
		archive_fmt:   '{post_id}_{num}'
		pattern:       '/user/([^/?#]+)'
		example:       'http://reactor.cc/user/USER'
		new:           fn () Site {
			return &ReactorUser{}
		}
	},
	Class{
		...site
		name:        'ReactorPostExtractor'
		subcategory: 'post'
		archive_fmt: '{post_id}_{num}'
		pattern:     r'/post/(\d+)'
		example:     'http://reactor.cc/post/12345'
		new:         fn () Site {
			return &ReactorPost{}
		}
	},
]

// Reactor is the base of the *reactor.cc extractors.
struct Reactor {
	extractor.Extractor
mut:
	path string
	gif  bool
}

// ReactorSite is a site whose items() is reactor_items().
interface ReactorSite {
	Site
mut:
	reactor() &Reactor
	// metadata collects metadata for extractor-job.
	metadata() Value
}

fn (mut x Reactor) reactor() &Reactor {
	return unsafe { &x }
}

fn (mut x Reactor) setup() ! {
	m := x.cls.match_(x.url) or { return }
	url := text.ensure_http_scheme(m.group(0), 'http://')
	pos := text.index(url, '/', 10) or {
		return value.new_error('ValueError', 'substring not found')
	}
	x.root = url[..pos]
	x.path = url[pos..]

	if x.category == 'reactor' {
		// set category based on domain name
		x.category, _, _ = text.rpartition(text.urlsplit(x.root).netloc, '.')
	}
}

fn (mut x Reactor) init() ! {
	x.gif = x.config('gif', v(false)).truthy()
}

// reactor_items is ReactorExtractor.items().
fn reactor_items(mut s ReactorSite) ! {
	mut x := s.reactor()
	data := s.metadata()
	x.yield_directory(data)!
	x.posts(fn [mut x, data] (post Value) ! {
		x.parse_post(post.s, fn [mut x, data] (image Value) ! {
			url := image.at('url')!.str()
			image.update(data)
			x.yield_url(url, text.nameext_from_url(url, image))!
		})!
	})!
}

fn (mut x Reactor) metadata() Value {
	return new_dict()
}

// posts emits all relevant post-objects.
fn (mut x Reactor) posts(emit Emit) ! {
	x.pagination(x.root + x.path, emit)!
}

fn (mut x Reactor) pagination(first string, emit Emit) ! {
	mut url := first
	for {
		response := x.request(url)!
		if response.history.len > 0 {
			// sometimes there is a redirect from
			// the last page of a listing (.../tag/<tag>/1)
			// to the first page (.../tag/<tag>)
			// which could cause an endless loop
			cnt_old := response.history[0].url.count('/')
			cnt_new := response.url.count('/')
			if cnt_old == 5 && cnt_new == 4 {
				return
			}
		}
		page := response.text()

		for post in text.extract_iter(page, '<div class="uhead">', '<div class="ufoot">') {
			emit(v(post))!
		}

		next := page.index("class='next'") or { return }
		pos := page[..next].last_index("class='current'") or { return }
		path, end := text.extract(page, "href='", "'", pos)
		if end == pos {
			return
		}
		url = x.root + path
	}
}

fn (mut x Reactor) parse_post(html string, emit Emit) ! {
	post, _, rest := text.partition(html, '<script type="application/ld+json">')
	if rest == '' {
		return
	}
	images := text.extract_iter(post, '<div class="image">', '</div>')
	end := rest.index('</') or { return value.new_error('ValueError', 'substring not found') }
	mut script := text.strip(rest[..end])

	data := util.json_loads(script) or {
		// remove control characters and escape backslashes
		script = script.bytes().filter(it >= 32).bytestr().replace('\\', '\\\\')
		util.json_loads(script) or {
			x.log.warning('Unable to parse JSON data: ${err.msg()}')
			return
		}
	}

	mut num := 0
	date := dt.parse_iso(data.at('datePublished')!)
	user := data.at('author', 'name')!
	description := text.unescape(data.at('description')!.to_str()!)
	headline := text.unescape(data.at('headline')!.to_str()!)
	mut title, _, mut tag_list := text.partition(headline, ' / ')
	_, _, id := text.rpartition(data.at('mainEntityOfPage', '@id')!.as_str('rpartition')!, '/')
	post_id := text.parse_int(id)

	if tag_list == '' {
		title, tag_list = tag_list, title
	}
	mut tags := tag_list.split(' :: ')
	tags.sort()

	for image in images {
		mut url := text.extr(image, ' src="', '"')
		if url == '' {
			continue
		}
		if url.starts_with('//') {
			url = 'http:' + url
		}
		width := text.extr(image, ' width="', '"')
		height := text.extr(image, ' height="', '"')
		_, _, name := text.rpartition(url, '-')
		image_id := name.all_before('.')
		num++

		if image.starts_with('<iframe ') { // embed
			url = 'ytdl:' + text.unescape(url)
		} else if !url.contains('/post/webm/') && !url.contains('/post/mp4/') {
			url = url.replace('/post/', '/post/full/')
		}

		if x.gif && (url.contains('/post/webm/') || url.contains('/post/mp4/')) {
			gif_url := text.extr(image, '<a href="', '"')
			if gif_url == '' {
				continue
			}
			url = gif_url
		}

		emit(dict({
			'url':         v(url)
			'post_id':     v(post_id)
			'image_id':    v(text.parse_int(image_id))
			'width':       v(text.parse_int(width))
			'height':      v(text.parse_int(height))
			'title':       v(title)
			'description': v(description)
			'tags':        v(tags)
			'date':        v(date)
			'user':        user
			'num':         v(num)
		}))!
	}
}

// last_group is the last group of the URL, unescaped and with spaces for '+'.
fn (x &Reactor) last_group() string {
	return text.unescape(x.group(-1)).replace('+', ' ')
}

struct ReactorTag {
	Reactor
}

fn (mut x ReactorTag) items() ! {
	reactor_items(mut x)!
}

fn (mut x ReactorTag) metadata() Value {
	return dict({
		'search_tags': v(x.last_group())
	})
}

struct ReactorSearch {
	Reactor
}

fn (mut x ReactorSearch) items() ! {
	reactor_items(mut x)!
}

fn (mut x ReactorSearch) metadata() Value {
	return dict({
		'search_tags': v(x.last_group())
	})
}

struct ReactorUser {
	Reactor
}

fn (mut x ReactorUser) items() ! {
	reactor_items(mut x)!
}

fn (mut x ReactorUser) metadata() Value {
	return dict({
		'user': v(x.last_group())
	})
}

struct ReactorPost {
	Reactor
}

fn (mut x ReactorPost) items() ! {
	post := x.request(x.root + x.path)!.text()
	pos := post.index('class="uhead">') or { return }
	x.parse_post(post[pos..], fn [mut x] (image Value) ! {
		if image.at('num')! == v(1) {
			x.yield_directory(image)!
		}
		url := image.at('url')!.str()
		x.yield_url(url, text.nameext_from_url(url, image))!
	})!
}
