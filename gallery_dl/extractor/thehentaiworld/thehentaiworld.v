// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://thehentaiworld.com/
module thehentaiworld

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?thehentaiworld\.com'

// site is what the classes have in common.
const site = Class{
	category:         'thehentaiworld'
	filename_fmt:     '{title} ({id}{num:?-//}).{extension}'
	archive_fmt:      '{id}_{num}'
	root:             'https://thehentaiworld.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'ThehentaiworldTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + '/tag/([^/?#]+)'
		example:       'https://thehentaiworld.com/tag/TAG/'
		new:           fn () Site {
			return &ThehentaiworldTag{}
		}
	},
	Class{
		...site
		name:        'ThehentaiworldPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'(/(?:video|(?:[\w-]+-)?hentai-image)s/([^/?#]+))'
		example:     'https://thehentaiworld.com/hentai-images/SLUG/'
		new:         fn () Site {
			return &ThehentaiworldPost{}
		}
	},
]

// Thehentaiworld is the base of the thehentaiworld extractors.
struct Thehentaiworld {
	extractor.Extractor
}

// ThehentaiworldSite is a site whose items() is post_items().
interface ThehentaiworldSite {
	Site
mut:
	extract_post(url string) !Value
	// posts emits the URLs of the relevant posts.
	posts(emit Emit) !
}

// post_items is upstream's ThehentaiworldExtractor.items().
fn post_items(mut s ThehentaiworldSite) ! {
	mut x := s.base()
	s.posts(fn [mut s, mut x] (post_url Value) ! {
		post := s.extract_post(post_url.str()) or {
			x.status |= 1
			x.log.warning('Failed to extract post ${post_url} (${exception.name(err)}: ${err.msg()})')
			return
		}

		if post.has('file_urls') {
			urls := post.get('file_urls').strings()
			post.set('count', urls.len)
			x.yield_directory(post)!
			for i, url in urls {
				post.set('num', i + 1)
				text.nameext_from_url(url, post)
				x.yield_url(url, post)!
			}
		} else {
			x.yield_directory(post)!
			url := post.at('file_url')!.str()
			text.nameext_from_url(url, post)
			x.yield_url(url, post)!
		}
	})!
}

fn (mut x Thehentaiworld) extract_post(url string) !Value {
	mut extr := text.extract_from(x.request(url)!.text())

	post := value.dict({
		'num':   v(0)
		'count': v(1)
		'title': v(text.unescape(text.strip(extr.get('<title>', '<'))))
		'id':    v(text.parse_int(extr.get(' postid-', ' ')))
		'slug':  v(extr.get(' post-', '"'))
	})
	tags_container := extr.get('id="tagsHead">', '</ul>')
	post.set('date', dt.parse_iso(extr.get('<li>Posted: ', '<')))

	c := value.slice(url, 27, 28)
	if c == '' {
		return value.new_error('IndexError', 'string index out of range')
	}
	if c == 'v' {
		post.set('type', 'video')
		post.set('width', 0)
		post.set('height', 0)
		post.set('votes', text.parse_int(extr.get('(<strong>', '</strong>')))
		post.set('score', text.parse_float(extr.get('<strong>', '<')))
		post.set('file_url', extr.get('<source src="', '"'))
	} else {
		post.set('type', match c {
			'g' { 'animated' }
			'3' { '3d cgi' }
			else { 'image' }
		})
		post.set('width', text.parse_int(extr.get('<li>Size: ', ' ')))
		post.set('height', text.parse_int(extr.get('x ', '<')))
		post.set('file_url', extr.get('a href="', '"'))
		post.set('votes', text.parse_int(extr.get('(<strong>', '</strong>')))
		post.set('score', text.parse_float(extr.get('<strong>', '<')))

		doujin := extr.get('<a id="prev-page"', '</div></div><')
		if doujin != '' {
			size := re.re(r'-220x\d+\.')
			mut file_urls := []string{}
			for src in text.extract_iter(doujin, 'class="border" src="', '"') {
				file_urls << size.sub('.', src)
			}
			post.set('file_urls', file_urls)
		}
	}

	mut tags := map[string][]string{}
	pattern := re.re(r'<li><a class="([^"]*)" href="[^"]*">([^<]+)')
	for m in pattern.findall_groups(tags_container) {
		tags[m[0]] << m[1]
	}
	mut tags_list := []string{}
	for key, val in tags {
		tags_list << val
		post.set(if key != '' { 'tags_' + key } else { 'tags_general' }, val)
	}
	post.set('tags', tags_list)

	return post
}

struct ThehentaiworldTag {
	Thehentaiworld
mut:
	per_page   int = 24
	page_start int = 1
	post_start int
}

fn (mut x ThehentaiworldTag) items() ! {
	post_items(mut x)!
}

fn (mut x ThehentaiworldTag) posts(emit Emit) ! {
	tag := x.group(0)
	x.kwdict.set('search_tags', tag)
	x.pagination('/tag/${tag}/', fn [mut x, emit] (url Value) ! {
		if x.post_start > 0 {
			x.post_start--
			return
		}
		emit(url)!
	})!
}

fn (mut x ThehentaiworldTag) skip_files(num int) !int {
	x.page_start += num / x.per_page
	x.post_start += num % x.per_page
	return num
}

fn (mut x ThehentaiworldTag) pagination(endpoint string, emit Emit) ! {
	base := x.root + endpoint
	mut pnum := x.page_start

	for {
		url := if pnum < 2 { base } else { '${base}page/${pnum}/' }
		page := x.request(url)!.text()

		thumbs := text.extr(page, 'id="thumbContainer"', '<script')
		for href in text.extract_iter(thumbs, ' href="', '"') {
			emit(v(href))!
		}

		if !page.contains('class="next"') {
			return
		}
		pnum++
	}
}

struct ThehentaiworldPost {
	Thehentaiworld
}

fn (mut x ThehentaiworldPost) items() ! {
	post_items(mut x)!
}

fn (mut x ThehentaiworldPost) posts(emit Emit) ! {
	emit(v('${x.root}${x.group(0)}/'))!
}
