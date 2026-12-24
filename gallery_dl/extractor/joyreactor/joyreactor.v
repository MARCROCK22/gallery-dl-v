// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://joyreactor.com/
module joyreactor

import encoding.base64
import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?joyreactor\.c(om|c)'

// site is what the classes have in common.
const site = Class{
	category:         'joyreactor'
	basecategory:     'reactor'
	filename_fmt:     '{post_id}_{num:>02}_{file_id}{title:?_//[b:200]}.{extension}'
	root:             'https://joyreactor.com'
	request_interval: '3.0-6.0'
}

pub const classes = [
	Class{
		...site
		name:        'JoyreactorPostExtractor'
		subcategory: 'post'
		archive_fmt: '{post_id}_{num}'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'http://joyreactor.com/post/12345'
		new:         fn () Site {
			return &JoyreactorPost{}
		}
	},
	Class{
		...site
		name:          'JoyreactorTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   '{search_tags}_{post_id}_{num}'
		pattern:       base_pattern + '(/tag/([^/?#]+)(?:/[^/?#]+)?)'
		example:       'http://joyreactor.com/tag/TAG'
		new:           fn () Site {
			return &JoyreactorTag{}
		}
	},
	Class{
		...site
		name:          'JoyreactorUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', 'user', '{user}']
		archive_fmt:   '{post_id}_{num}'
		pattern:       base_pattern + '(/user/([^/?#]+)(?:/[^/?#]+)?)'
		example:       'http://joyreactor.com/user/USER'
		new:           fn () Site {
			return &JoyreactorUser{}
		}
	},
	Class{
		...site
		name:          'JoyreactorSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   '{search_tags}_{post_id}_{num}'
		pattern:       base_pattern + '(/search/([^/?#]+)(?:/[^/?#]+)?)'
		example:       'http://joyreactor.com/search/TAG'
		new:           fn () Site {
			return &JoyreactorSearch{}
		}
	},
]

// Joyreactor is the base of the joyreactor extractors.
struct Joyreactor {
	extractor.Extractor
mut:
	embeds         bool
	metadata       bool
	videos         bool
	videos_formats Value
}

// Post is a tuple of upstream's posts().
struct Post {
	html string
	data Value
}

type EmitPost = fn (Post) !

// JoyreactorSite is a site whose items() is joyreactor_items().
interface JoyreactorSite {
	Site
mut:
	joyreactor() &Joyreactor
	// posts emits the HTML of all posts, with their data from the API.
	posts(emit EmitPost) !
}

fn (mut x Joyreactor) joyreactor() &Joyreactor {
	return unsafe { &x }
}

fn (mut x Joyreactor) setup() ! {
	x.root = 'https://joyreactor.c' + x.group(0)
}

fn (mut x Joyreactor) init() ! {
	x.embeds = x.config('embeds', v(false)).truthy()
	x.metadata = x.config('metadata', v(false)).truthy()
	x.videos = x.config('videos', v(true)).truthy()
	x.videos_formats = x.config('format')

	if x.videos_formats.is_str() {
		x.videos_formats = v(x.videos_formats.s.split(','))
	}
}

// joyreactor_items is JoyreactorExtractor.items().
fn joyreactor_items(mut s JoyreactorSite) ! {
	mut x := s.joyreactor()
	headers := dict({
		'Referer': v(x.root + '/')
	})
	dfmt := if x.group(0) == 'c' { '%d.%m.%y, %H:%M' } else { '%d/%m/%y, %H:%M' }

	s.posts(fn [mut x, headers, dfmt] (p Post) ! {
		files := x.extract_files(p.html)!

		mut extr := text.extract_from(p.html)
		post := new_dict()
		post.set('count', files.len)
		post.set('user', text.unescape(extr.get(' alt="', '"')))
		post.set('user_id', extr.get('/avatar/user/', '"'))
		post.set('tags', text.split_html(extr.get('class="post-tags', '</div>'))#[1..])
		post.set('content', extr.get('class="post-content">', '<div class="post-footer">'))
		date := extr.get('</span></button>', '</div>')
		post.set('date', date)
		post.set('post_id', extr.get('"/post/', '"'))
		post.set('_http_headers', headers)

		if p.data.is_none() {
			if x.metadata {
				return value.new_error('UnboundLocalError',
					"local variable 'dfmt' referenced before assignment")
			}
			post.set('date', dt.parse(date.all_after_last('>'), dfmt))
		} else {
			post.set('date', dt.parse_iso(p.data.get('createdAt')))
			post.set('nsfw', p.data.get('nsfw'))
			post.set('unsafe', p.data.get('unsafe'))
			post.set('banned', p.data.get('banned'))
			post.set('comments', p.data.get('commentsCount'))
			post.set('rating', p.data.get('rating'))
			seo := p.data.get('seoAttributes')
			if seo.truthy() {
				post.set('title', seo.get('title'))
			}
		}

		x.yield_directory(post)!
		for i, file in files {
			post.set('num', i + 1)
			url := file.at('file_url')!.str()
			text.nameext_from_url(url, post)
			post.update(file)
			post.set('file_id', post.at('filename')!.str().all_after_last('-'))
			x.yield_url(url, post)!
		}
	})!
}

fn (mut x Joyreactor) extract_files(html string) ![]Value {
	mut files := []Value{}
	mut last := ''

	for src in text.extract_iter(html, 'src="', '"') {
		if src.contains('/avatar/') || last == src {
			continue
		}
		last = src

		if !src.contains('.joyreactor.c') {
			if !x.embeds {
				continue
			}
			files << dict({
				'file_url': v('ytdl:' + src)
				'type':     v('embed')
			})
		} else if src.contains('/webm/') {
			if !x.videos {
				continue
			}
			if x.videos_formats.is_none() {
				files << dict({
					'file_url': v(src)
					'type':     v('video')
					'format':   v('webm')
				})
			} else {
				for fmt in x.videos_formats.iter()! {
					lhs, _, rhs := text.rpartition(src, '/webm/')
					name := if i := rhs.index('.') { rhs[..i] } else { value.slice(rhs, 0, -1) }
					files << dict({
						'file_url': v('${lhs}/${fmt}/${name}.${fmt}')
						'type':     v('video')
						'format':   fmt
					})
				}
			}
		} else {
			lhs, _, rhs := text.rpartition(src, '/')
			files << dict({
				'file_url': v('${lhs}/full/${rhs}')
				'type':     v('image')
			})
		}
	}

	return files
}

fn (mut x Joyreactor) request_graphql(opname string, variables Value) !Value {
	url := 'https://api.joyreactor.com/graphql'
	headers := {
		'Referer': x.root + '/'
		'Origin':  x.root
	}
	data := dict({
		'variables': variables
		'query':     v(graphql[opname])
	})
	return x.request_json(url, method: 'POST', headers: headers, json: data, interval: false)!.at('data')!
}

fn (mut x Joyreactor) pagination(first string, opname string, variables Value, emit EmitPost) ! {
	mut url := first
	mut path := ?string(none)

	for {
		html := x.request(url)!.text()
		mut html_posts := html.split('class="content"')[1..].clone()

		if path == none {
			if html_posts.len == 0 {
				return value.new_error('IndexError', 'list index out of range')
			}
			if html_posts[0].contains('class="expand-wrapper relative"><div class="absolute') {
				html_posts.delete(0)
			}
		}

		pgn := text.extr(html, 'ant-pagination-next', '</li>')
		next := text.extr(pgn, 'href="', '"')
		path = next

		if x.metadata {
			variables.set('page', if next != '' {
				v(text.parse_int(next.all_after_last('/')) + 1)
			} else {
				value.none_
			})
			data := x.request_graphql(opname, variables)!
			values := data.values()
			if values.len == 0 {
				return value.new_error('KeyError', "'popitem(): dictionary is empty'")
			}
			data_posts := values.last().at('postPager', 'posts')!.iter()!
			for i, post in html_posts {
				if i >= data_posts.len {
					break
				}
				emit(Post{post, data_posts[i]})!
			}
		} else {
			for post in html_posts {
				emit(Post{
					html: post
				})!
			}
		}

		if !next.ends_with('/1/rev') {
			break
		}
		url = x.root + next
	}
}

struct JoyreactorPost {
	Joyreactor
}

fn (mut x JoyreactorPost) items() ! {
	joyreactor_items(mut x)!
}

fn (mut x JoyreactorPost) posts(emit EmitPost) ! {
	pid := x.group(1)
	url := '${x.root}/post/${pid}'
	page := x.request(url)!.text()
	html := text.extr(page, 'class="content"', 'class="comment"')

	mut data := value.none_
	if x.metadata {
		data = x.request_graphql('IdPostPageQuery', dict({
			'id':           v(base64.encode_str('Post:' + pid))
			'isAuthorised': v(false)
		}))!.at('node')!
	}

	emit(Post{html, data})!
}

struct JoyreactorTag {
	Joyreactor
}

fn (mut x JoyreactorTag) items() ! {
	joyreactor_items(mut x)!
}

fn (mut x JoyreactorTag) posts(emit EmitPost) ! {
	tag := text.unquote(x.group(2))
	x.kwdict.set('search_tags', tag)

	variables := dict({
		'name':         v(tag)
		'page':         value.none_
		'lineType':     v('GOOD')
		'isAuthorised': v(false)
		'isHomepage':   v(false)
	})
	x.pagination(x.root + x.group(1), 'TagPageQuery', variables, emit)!
}

struct JoyreactorUser {
	Joyreactor
}

fn (mut x JoyreactorUser) items() ! {
	joyreactor_items(mut x)!
}

fn (mut x JoyreactorUser) posts(emit EmitPost) ! {
	variables := dict({
		'username':     v(text.unquote(x.group(2)))
		'page':         value.none_
		'lineType':     v('GOOD')
		'isAuthorised': v(false)
		'isHomepage':   v(false)
	})
	x.pagination(x.root + x.group(1), 'UserProfilePageQuery', variables, emit)!
}

struct JoyreactorSearch {
	Joyreactor
}

fn (mut x JoyreactorSearch) items() ! {
	joyreactor_items(mut x)!
}

fn (mut x JoyreactorSearch) posts(emit EmitPost) ! {
	query := text.unquote(x.group(2))
	x.kwdict.set('search_tags', query)

	variables := dict({
		'query':        v(query)
		'page':         value.none_
		'tagNames':     new_list()
		'username':     value.none_
		'isAuthorised': v(false)
		'showUnsafe':   value.none_
		'showNsfw':     v(true)
		'showOnlyNsfw': v(false)
		'minRating':    value.none_
		'maxRating':    value.none_
		'sortByDate':   v(false)
		'sortByRating': v(false)
	})

	x.pagination(x.root + x.group(1), 'SearchPageQuery', variables, emit)!
}
