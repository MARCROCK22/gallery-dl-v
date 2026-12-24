// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.bellazon.com/
module bellazon

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?bellazon\.com/main'

// site is what the classes have in common.
const site = Class{
	category:      'bellazon'
	directory_fmt: ['{category}', '{thread[section]}', '{thread[title]} ({thread[id]})']
	filename_fmt:  '{post[id]}_{num:>02}_{id}_{filename}.{extension}'
	archive_fmt:   '{post[id]}/{id}_{filename}'
	root:          'https://www.bellazon.com/main'
}

pub const classes = [
	Class{
		...site
		name:        'BellazonPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'(/topic/\d+-[^/?#]+(?:/page/\d+)?)/?#(?:findC|c)omment-(\d+)'
		example:     'https://www.bellazon.com/main/topic/123-SLUG/#findComment-12345'
		new:         fn () Site {
			return &Post{}
		}
	},
	Class{
		...site
		name:        'BellazonThreadExtractor'
		subcategory: 'thread'
		pattern:     base_pattern + r'(/topic/\d+-[^/?#]+)(?:/page/(\d+))?'
		example:     'https://www.bellazon.com/main/topic/123-SLUG/'
		new:         fn () Site {
			return &Thread{}
		}
	},
	Class{
		...site
		name:        'BellazonForumExtractor'
		subcategory: 'forum'
		pattern:     base_pattern + r'(/forum/\d+-[^/?#]+)(?:/page/(\d+))?'
		example:     'https://www.bellazon.com/main/forum/123-SLUG/'
		new:         fn () Site {
			return &Forum{}
		}
	},
]

const find_urls = re.re(r'(?s)<((?:video .*?<source [^>]*?src|a [^>]*?href)="([^"]+).*?</a>|img [^>]*?src="([^"]+)"[^>]*>)')

// PostsSite is a site whose items() is posts_items().
interface PostsSite {
	Site
mut:
	posts(emit Emit) !
}

// Bellazon is the base of all extractors.
struct Bellazon {
	extractor.Extractor
}

// posts_items is BellazonExtractor.items().
fn posts_items(mut s PostsSite) ! {
	mut x := s.base()
	native := [x.root + '/', x.root[6..] + '/']
	quotes := x.config('quoted', v(false)).truthy()

	s.posts(fn [mut x, native, quotes] (post Value) ! {
		content := post.at('content')!.str()
		urls := find_urls.findall_groups(if quotes { content } else { remove_quotes(content)! })

		data := value.dict({
			'post': post
		})
		post.set('count', urls.len)
		data.set('count', urls.len)

		x.yield_directory(data)!
		data.set('num', 0)
		data.set('num_internal', 0)
		data.set('num_external', 0)
		for groups in urls {
			info, url_img := groups[0], groups[2]
			mut url := groups[1]
			if url_img != '' {
				full := text.extr(info, 'data-full-image="', '"')
				url = text.unescape(if full != '' { full } else { url_img })
			} else {
				url = text.unescape(url)
			}

			if native.any(url.starts_with(it)) {
				if url.contains('/main/style_emoticons/') || url.contains('/uploads/emoticons/')
					|| url.contains('/public/style_') || url.contains('/profile/')
					|| url.contains('/topic/') {
					continue
				}
				if url.contains('/main/login/') {
					x.log.warning("'Image hidden for guests'")
					continue
				}
				data.set('num', data.get('num').int() + 1)
				data.set('num_internal', data.get('num_internal').int() + 1)
				dc := data.copy()
				alt := text.extr(info, ' alt="', '"')
				if alt == '' || (alt.starts_with('post-') && alt.contains('_thumb.')) {
					text.nameext_from_url(url, dc)
				} else {
					name := text.unescape(alt)
					dc.set('name', name)
					dc.set('filename', name.all_before('.'))
				}

				dc.set('id', text.extr(info, 'data-fileid="', '"'))
				ext := text.extr(info, 'data-fileext="', '"')
				if ext != '' {
					dc.set('extension', ext)
				} else if url.contains('/core/interface/file/attachment.php')
					|| url.contains('/main/index.php?') {
					if !dc.get('id').truthy() {
						params := text.parse_query(url.all_after('?'))
						dc.set('id', params.get('id').or_(params.get('attach_id')))
					}
					mut name := text.strip(text.extr(info, '>', '<'))
					if name != '' {
						name = text.unescape(name)
						dc.set('name', name)
						text.nameext_from_name(name, dc)
					}
				} else {
					dc.set('extension', text.ext_from_url(url))
				}

				if url[0] == `/` {
					url = 'https:' + url
				}
				x.yield_url(url, dc)!
			} else {
				data.set('num', data.get('num').int() + 1)
				data.set('num_external', data.get('num_external').int() + 1)
				x.yield_queue(url, data)!
			}
		}
	})!
}

// pagination emits the pages from the first one on, or only the one whose number is given.
fn (mut x Bellazon) pagination(path string, page_num string, emit fn (string) !) ! {
	base := x.root + path
	single := page_num != ''
	mut pnum := 1
	mut url := if single { '${base}/page/${page_num}/' } else { base + '/' }

	for {
		page := x.request(url)!.text()

		emit(page)!

		if single || !page.contains(' rel="next" ')
			|| text.extr(page, ' rel="next" data-page=\'', "'") == pnum.str() {
			return
		}
		pnum++
		url = '${base}/page/${pnum}/'
	}
}

// pagination_reverse emits the pages from the last one, or the one whose number is given, to the first.
fn (mut x Bellazon) pagination_reverse(path string, page_num string, emit fn (string) !) ! {
	base := x.root + path

	mut url := '${base}/page/${if page_num == '' { '9999' } else { page_num }}/'
	response := x.request(url)!
	parts := text.rsplit(response.url, '/', 3)
	mut pnum := if parts[1] == 'page' { text.parse_int(parts[2]) } else { i64(1) }
	mut page := response.text()

	for {
		emit(page)!

		pnum--
		if pnum > 1 {
			url = '${base}/page/${pnum}/'
		} else if pnum == 1 {
			url = base + '/'
		} else {
			return
		}

		page = x.request(url)!.text()
	}
}

fn (x &Bellazon) parse_thread(page string) !Value {
	schema := x.extract_jsonld(page)!
	author := schema.at('author')!
	stats := schema.at('interactionStatistic')!
	url_t := schema.at('url')!.as_str('rsplit')!
	url_a := author.get('url').or_(v('')).as_str('rsplit')!

	path := text.split_html(text.extr(page, '<nav class="ipsBreadcrumb', '</nav>'))#[2..-1].clone()

	info := new_dict()
	info.set('url', url_t)
	info.set('path', path)
	info.set('title', schema.at('headline')!)
	info.set('views', stats.idx(0)!.at('userInteractionCount')!)
	info.set('posts', stats.idx(1)!.at('userInteractionCount')!)
	info.set('date', dt.parse_iso(schema.at('datePublished')!))
	info.set('date_updated', dt.parse_iso(schema.at('dateModified')!))
	info.set('description', text.strip(text.unescape(schema.at('text')!.to_str()!)))
	info.set('section', v(path).idx(-2)!)
	info.set('author', author.at('name')!)
	info.set('author_url', url_a)

	id, slug := id_and_slug(url_t)!
	info.set('id', id)
	info.set('slug', text.unquote(slug))

	author_id, author_slug := if url_a != '' { id_and_slug(url_a)! } else { '', '' }
	info.set('author_id', author_id)
	info.set('author_slug', author_slug)

	return info
}

fn parse_post(html string) !Value {
	mut extr := text.extract_from(html)

	post := new_dict()
	post.set('id', extr.get('id="elComment_', '"'))
	url_a := extr.get(" href='", "'")
	post.set('author_url', url_a)
	post.set('date', dt.parse_iso(extr.get("datetime='", "'")))
	content := extr.get('<!-- Post content -->', '<menu data-ips-hook=')

	beg := (content.index('>') or { -1 }) + 1
	sig := (content.last_index('<div data-role="memberSignature"') or { -1 }) + 1
	searched := if sig != 0 { content[..sig] } else { content }
	inner := if end := searched.last_index('\n\t\t</div>') {
		if beg < end { content[beg..end] } else { '' }
	} else {
		value.slice(content[beg..], 0, -1)
	}
	post.set('content', text.strip(inner))

	author_id, author_slug := if url_a != '' { id_and_slug(url_a)! } else { '', '' }
	post.set('author_id', author_id)
	post.set('author_slug', author_slug)

	return post
}

// id_and_slug splits the last part of a URL like '.../topic/123-slug/'.
fn id_and_slug(url string) !(string, string) {
	parts := text.rsplit(url, '/', 2)
	if parts.len < 2 {
		return value.new_error('IndexError', 'list index out of range')
	}
	id, _, slug := text.partition(parts[1], '-')
	return id, slug
}

fn remove_quotes(html string) !string {
	mut content := html
	for {
		beg := content.index('<blockquote') or { break }
		mut end := quote_end(content, beg)!
		for _ in 0 .. content[beg + 11..end].count('<blockquote') {
			end = quote_end(content, end + 13)!
		}
		content = content[..beg] + content#[end + 13..]
	}
	return content
}

fn quote_end(content string, pos int) !int {
	return text.index(content, '</blockquote', pos) or {
		return value.new_error('ValueError', 'substring not found')
	}
}

struct Post {
	Bellazon
}

fn (mut x Post) items() ! {
	posts_items(mut x)!
}

fn (mut x Post) posts(emit Emit) ! {
	path, post_id := x.group(0), x.group(1)
	page := x.request(x.root + path)!.text()

	pos := page.index('id="elComment_' + post_id) or { return exception.not_found('post') }
	start := characters_before(page, pos, 100)
	html, end := text.extract(page, '<article ', '</article>', start)

	x.kwdict.set('thread', x.parse_thread(page)!)
	if end == start {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'index'")
	}
	emit(parse_post(html)!)!
}

// characters_before is the position of the character `num` characters before `pos`. Like a negative
// index of Python, it counts from the end when there are not that many.
fn characters_before(s string, pos int, num int) int {
	mut i := pos
	mut left := num
	for left > 0 && i > 0 {
		i--
		if s[i] & 0xc0 != 0x80 {
			left--
		}
	}
	return if left > 0 && pos < s.len { characters_before(s, s.len, left) } else { i }
}

struct Thread {
	Bellazon
}

fn (mut x Thread) items() ! {
	posts_items(mut x)!
}

fn (mut x Thread) posts(emit Emit) ! {
	order := x.config('order-posts')
	reverse := !order.truthy() || order.idx(0)!.str() in ['d', 'r']

	parse_page := fn [mut x, reverse, emit] (page string) ! {
		if !x.kwdict.has('thread') {
			x.kwdict.set('thread', x.parse_thread(page)!)
		}
		mut posts := text.extract_iter(page, '<article ', '</article>')
		if reverse {
			posts.reverse_in_place()
		}
		for html in posts {
			emit(parse_post(html)!)!
		}
	}
	if reverse {
		x.pagination_reverse(x.group(0), x.group(1), parse_page)!
	} else {
		x.pagination(x.group(0), x.group(1), parse_page)!
	}
}

struct Forum {
	Bellazon
}

fn (mut x Forum) items() ! {
	data := value.dict({
		'_extractor': v('BellazonThreadExtractor')
	})
	x.pagination(x.group(0), x.group(1), fn [mut x, data] (page string) ! {
		for row in text.extract_iter(page, '<li data-ips-hook="topicRow"', '</') {
			x.yield_queue(text.extr(row, 'href="', '"'), data)!
		}
	})!
}
