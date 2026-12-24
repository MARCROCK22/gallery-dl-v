// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for XenForo forums
module xenforo

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.unicodedata
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, v }

const family = extractor.new_family('xenforo', [
	Instance{
		category: 'simpcity'
		root:     'https://simpcity.cr'
		pattern:  r'(?:www\.)?simpcity\.(?:cr|su)'
		info:     dict({
			'cookies': v([v('ogaddgmetaprof_user')])
		})
	},
	Instance{
		category: 'nudostarforum'
		root:     'https://nudostar.com/forum'
		pattern:  r'(?:www\.)?nudostar\.com/forum'
	},
	Instance{
		category: 'atfforum'
		root:     'https://allthefallen.moe/forum'
		pattern:  r'(?:www\.)?allthefallen\.moe/forum'
	},
	Instance{
		category: 'celebforum'
		root:     'https://celebforum.cc'
		pattern:  r'(?:www\.)?celebforum\.(?:cc|to)'
	},
	Instance{
		category: 'titsintops'
		root:     'https://titsintops.com/phpBB2'
		pattern:  r'(?:www\.)?titsintops\.com/phpBB2'
	},
	Instance{
		category: 'socialmediagirlsforum'
		root:     'https://forums.socialmediagirls.com'
		pattern:  r'forums\.socialmediagirls\.com'
	},
	Instance{
		category: 'blacktowhite'
		root:     'https://www.blacktowhite.net'
		pattern:  r'(?:www\.)?blacktowhite\.net'
	},
	Instance{
		category: 'xamvn'
		pattern:  r'(?:www\.)?xamvn\.(?:help|lat|lifestyle|team|work)'
	},
	Instance{
		category: 'thefappeningforum'
		root:     'https://thefappeningblog.com/forum'
		pattern:  r'(?:www\.)?thefappeningblog\.com/forum'
	},
	Instance{
		category: 'thirsthub'
		root:     'https://thirsthub.cc'
		pattern:  r'thirsthub\.cc'
	},
	Instance{
		category: 'darkwanderer'
		root:     'https://darkwanderer.net'
		pattern:  r'(?:www\.)?darkwanderer\.net'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'xenforo'
	archive_fmt:  '{id}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'XenforoPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{thread[section]}', '{thread[title]} ({thread[id]})']
		filename_fmt:  '{post[id]}_{num:>02}{id:?_//}_{filename}.{extension}'
		archive_fmt:   '{post[id]}/{type[0]}{id}_{filename}'
		pattern:       r'(/(?:index\.php\?)?th(?:read[sz]?|ema)/[^/?#]+/(?:page-\d+)?#?post-|/posts/)(\d+)'
		example:       'https://simpcity.cr/threads/TITLE.12345/post-54321'
		new:           fn () Site {
			return &XenforoPost{}
		}
	},
	Class{
		...site
		name:          'XenforoThreadExtractor'
		subcategory:   'thread'
		directory_fmt: ['{category}', '{thread[section]}', '{thread[title]} ({thread[id]})']
		filename_fmt:  '{post[id]}_{num:>02}{id:?_//}_{filename}.{extension}'
		archive_fmt:   '{post[id]}/{type[0]}{id}_{filename}'
		pattern:       r'(/(?:index\.php\?)?th(?:read[sz]?|ema)/(?:[^/?#]+\.)?\d+)(?:/page-(\d+))?'
		example:       'https://simpcity.cr/threads/TITLE.12345/'
		new:           fn () Site {
			return &XenforoThread{}
		}
	},
	Class{
		...site
		name:          'XenforoForumExtractor'
		subcategory:   'forum'
		directory_fmt: ['{category}', '{thread[section]}', '{thread[title]} ({thread[id]})']
		filename_fmt:  '{post[id]}_{num:>02}{id:?_//}_{filename}.{extension}'
		archive_fmt:   '{post[id]}/{type[0]}{id}_{filename}'
		pattern:       r'(/(?:index\.php\?)?forums?/(?:[^/?#]+\.)?[^/?#]+)(?:/page-(\d+))?'
		example:       'https://simpcity.cr/forums/TITLE.123/'
		new:           fn () Site {
			return &XenforoForum{}
		}
	},
	Class{
		...site
		name:          'XenforoMediaUserExtractor'
		subcategory:   'media-user'
		directory_fmt: ['{category}', 'Media', '{author_slug}']
		pattern:       r'(/(?:index\.php\?)?)me(?:dia/users/([^/?#]+)(?:/page-(\d+))?|mbers/([^/?#]+)/#xfmgMedia)'
		example:       'https://simpcity.cr/media/users/USER.123/'
		new:           fn () Site {
			return &XenforoMediaUser{}
		}
	},
	Class{
		...site
		name:          'XenforoMediaAlbumExtractor'
		subcategory:   'media-album'
		directory_fmt: ['{category}', 'Media', 'Albums', '{album[slug]} ({album[id]})']
		pattern:       r'(/(?:index\.php\?)?media/albums/([^/?#]+))(?:/page-(\d+))?'
		example:       'https://simpcity.cr/media/albums/ALBUM.123/'
		new:           fn () Site {
			return &XenforoMediaAlbum{}
		}
	},
	Class{
		...site
		name:          'XenforoMediaCategoryExtractor'
		subcategory:   'media-category'
		directory_fmt: ['{category}', 'Media', 'Category', '{mcategory}']
		pattern:       r'(/(?:index\.php\?)?media/categories/([^/?#]+))(?:/page-(\d+))?'
		example:       'https://simpcity.cr/media/categories/CATEGORY.123/'
		new:           fn () Site {
			return &XenforoMediaCategory{}
		}
	},
	Class{
		...site
		name:          'XenforoMediaItemExtractor'
		subcategory:   'media-item'
		directory_fmt: ['{category}', 'Media', "{author_slug|''}"]
		pattern:       r'(/(?:index\.php\?)?media/((?:[^/?#]+\.)\d+))'
		example:       'https://simpcity.cr/media/NAME.123/'
		new:           fn () Site {
			return &XenforoMediaItem{}
		}
	},
	Class{
		...site
		name:          'XenforoProfileExtractor'
		subcategory:   'profile'
		directory_fmt: ['{category}', 'Profiles', '{profile[name]}']
		filename_fmt:  '{post[id]}_{num:>02}{id:?_//}_{filename}.{extension}'
		pattern:       r'(/(?:index\.php\?)?members/[^/?#]+)(?:/page-(\d+))?'
		example:       'https://simpcity.cr/members/USER.123/'
		new:           fn () Site {
			return &XenforoProfile{}
		}
	},
]

const url_pattern = r'(?s)(?:<video (.*?\ssrc="[^"]+".*?)</video>' +
	r'|<a [^>]*?href="([^"]*?/(?:index\.php\?)?attachments/[^"]+".*?)</a>' +
	r'|<div class="bb(?:Image|Media)Wrapper[^>]*?data-src="([^"]+".*?) />' +
	r'|(?:<a [^>]*?href=["' + r"']|<iframe [^>]*?src=[" + r'"' + r"']|onclick=" +
	r'"loadMedia\(this, ' + r"')([^" + r'"' + r"']+[^<]*?<))"

// Xenforo is the base of the xenforo extractors.
struct Xenforo {
	extractor.Extractor
mut:
	cookies_names []string
}

// XenforoSite is a site whose items() is post_items().
interface XenforoSite {
	Site
mut:
	xenforo() &Xenforo
	// posts emits all relevant posts.
	posts(emit Emit) !
}

fn (mut x Xenforo) xenforo() &Xenforo {
	return unsafe { &x }
}

fn (mut x Xenforo) setup() ! {
	x.cookies_domain = x.root.split('/')[2] or {
		return value.new_error('IndexError', 'list index out of range')
	}
	x.cookies_names = x.config_instance('cookies').or_(v(['xf_user'])).iter()!.map(it.str())
}

// post_items is XenforoExtractor.items().
fn post_items(mut s XenforoSite) ! {
	mut x := s.xenforo()
	x.login()!

	embeds := x.config('embeds', v(true)).truthy()
	quotes := x.config('quoted', v(false)).truthy()
	attachments := x.config('attachments', v(true)).truthy()

	s.posts(fn [mut x, embeds, quotes, attachments] (post Value) ! {
		mut content := post.at('content')!.str()
		if !quotes {
			content = remove_quotes(content)!
		}

		mut urls := re.re(url_pattern).findall_groups(content)
		if embeds && content.contains('data-s9e-mediaembed-iframe=') {
			x.extract_embeds(mut urls, post, content)!
		}
		if attachments && post.at('attachments')!.truthy() {
			extract_attachments(mut urls, post)!
		}

		x.post_files(post, urls)!
	})!
}

// post_files sends the files of a post: [video, attachment, image, other URL], of which one is set.
fn (mut x Xenforo) post_files(post Value, urls [][]string) ! {
	base := x.base_url()
	data := dict({
		'post': post
	})
	data.set('count', urls.len)
	post.set('count', urls.len)
	x.yield_directory(data)!

	mut id_last := i64(0)
	mut num, mut num_internal, mut num_external := 0, 0, 0
	data.set('_http_expected_status', [v(403)])
	data.set('_http_validate', value.func('_validate', fn [mut x] (args []Value) !Value {
		return v(x.validate(args[0])!)
	}))
	data.set('num', num)
	data.set('num_internal', num_internal)
	data.set('num_external', num_external)
	for entry in urls {
		video, inl, bb := entry[0], entry[1], entry[2]
		mut ext := entry[3]
		if ext != '' {
			if ext[0] == `#` {
				continue
			}
			if ext[0] == `/` {
				if ext.starts_with('//') {
					ext = 'https:' + ext.all_before("'")
				} else if ext.starts_with('/goto/link-confirmation?') {
					params := text.parse_query(text.unescape(ext[24..]))
					ext = b64decode(params.at('url')!.str())!
				} else if ext.starts_with('/redirect/') {
					to := text.extr(ext, '?to=', '&')
					html := text.strip(text.extr(ext, '>', '<'))
					if to != '' {
						ext = b64decode(to)!
					} else if html != '' {
						ext = text.unescape(html)
					}
				} else {
					continue
				}
			} else {
				ext = ext.all_before('"')
			}
			if ext.starts_with('https://anonym.es/?') {
				ext = text.unquote(ext[19..])
			}
			num++
			num_external++
			data.set('num', num)
			data.set('num_external', num_external)
			data.set('type', 'external')
			x.yield_queue(ext, data)!
		} else if video != '' {
			num++
			num_internal++
			data.set('num', num)
			data.set('num_internal', num_internal)
			data.set('type', 'video')
			url := text.extr(video, 'src="', '"')
			text.nameext_from_url(url, data)
			data.set('id', text.parse_int(data.at('filename')!.str().all_before('-')))
			x.yield_url(absolute(base, url)!, data)!
		} else if bb != '' || inl != '' {
			inline_ := if bb != '' { bb } else { inl }
			url := if end := inline_.index('"') {
				inline_[..end]
			} else {
				value.slice(inline_, 0, -1)
			}
			slash := last_slash(url)
			part := if slash < 0 { value.slice(url, -1) } else { url[slash..] }
			name, _, id_ := text.rpartition(part.trim('/'), '.')
			mut id := text.parse_int(id_)
			data.set('id', id)
			mut direct := false
			if id == 0 {
				file := text.nameext_from_url(text.unescape(url))
				extension := file.at('extension')!.str()
				direct = extension != '' && !is_decimal(extension)
				if direct {
					data.update(file)
					id = text.parse_int(file.at('filename')!.str().all_before('-'))
					data.set('id', id)
				}
			}
			if id != 0 {
				if id == id_last {
					id_last = 0
					continue
				} else {
					id_last = id
				}
			}
			mut alt := text.extr(inline_, 'alt="', '"')
			if alt == '' {
				alt = text.extr(inline_, 'title="', '"')
			}
			filename, _, extension := text.rpartition(name, '-')
			if alt != '' {
				text.nameext_from_name(alt, data)
				if !data.at('extension')!.truthy() {
					data.set('extension', extension)
				}
			} else if !direct {
				data.set('filename', filename)
				data.set('extension', extension)
			}
			num++
			num_internal++
			data.set('num', num)
			data.set('num_internal', num_internal)
			data.set('type', 'inline')
			x.yield_url(absolute(base, url)!, data)!
		}
	}
}

// base_url is the root without its path.
fn (x &Xenforo) base_url() string {
	pos := text.index(x.root, '/', 8) or { return x.root }
	return x.root[..pos]
}

fn absolute(base string, url string) !string {
	if url == '' {
		return value.new_error('IndexError', 'string index out of range')
	}
	return if url[0] == `/` { base + url } else { url }
}

// last_slash is the position of the last slash before the last character, or -1.
fn last_slash(url string) int {
	return if url == '' { -1 } else { url[..url.len - 1].last_index('/') or { -1 } }
}

// last_segment is the last part of the path of a URL, which ends with a slash.
fn last_segment(url string) string {
	return value.slice(url[last_slash(url) + 1..], 0, -1)
}

type PageFn = fn (page string) !

// order_posts is the first letter of the 'order-posts' option, '' when it is not set.
fn (x &Xenforo) order_posts() !string {
	order := x.config('order-posts')
	return if order.truthy() { order.idx(0)!.str() } else { '' }
}

fn (mut x Xenforo) items_media(path string, pnum string, callback ?PageFn) ! {
	reverse := x.order_posts()! in ['d', 'r']
	meta := x.config('metadata').truthy()
	base := x.base_url()

	emit := fn [mut x, reverse, meta, base] (page string) ! {
		mut posts := page.split('<div class="itemList-item js-inlineModContainer')[1..].clone()
		if reverse {
			posts.reverse_in_place()
		}

		for html in posts {
			href, pos := text.extract(html, 'href="', '"')
			if pos == 0 {
				return value.new_error('TypeError', 'can only concatenate str (not "NoneType") to str')
			}
			name, _ := text.extract(html, "alt='", "'", pos)

			mut url := base + href
			mut media := value.none_
			if meta {
				url, media = x.extract_media_ex(url, last_segment(href))!
			} else {
				url, media = extract_media(url, last_segment(href))
			}
			if url.ends_with('/register/full') {
				x.warn_auth()
				continue
			}
			if !meta && name != '' {
				text.nameext_from_name(text.unescape(name), media)
			}

			x.yield_directory(media)!
			x.yield_url(url, media)!
		}
	}
	if reverse {
		x.pagination_reverse(path, pnum, callback, emit)!
	} else {
		x.pagination(path, pnum, callback, '', emit)!
	}
}

fn (mut x Xenforo) request_page(url string) !&http.Response {
	response := x.request(url) or {
		if exc := exception.get(err) {
			if exc.kind.is_a(.http) && exc.status == 403
				&& exc.response.content()!.bytestr().contains('>Log in<') {
				return require_auth(exc.response.text())
			}
		}
		return err
	}
	if response.history.len > 0 && response.url.ends_with('/register') {
		return require_auth(response.text())
	}
	return response
}

fn (mut x Xenforo) login() ! {
	if x.cookies_check(x.cookies_names, subdomains: true) {
		return
	}

	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('xenforo._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password)!
		}, exp: 365 * 86400, mem: false)!)
	}
}

fn (mut x Xenforo) login_impl(username string, password util.Secret) !Value {
	x.log.info('Logging in as ${username}')

	url := x.root + '/login/login'
	page := x.request(url)!.text()
	data := dict({
		'_xfToken':    v(text.extr(page, 'name="_xfToken" value="', '"'))
		'login':       v(username)
		'password':    v(password.str())
		'remember':    v('1')
		'_xfRedirect': v('')
	})
	response := x.request(url, method: 'POST', data: data)!

	if response.history.len == 0 {
		err := extract_error(response.text())
		return exception.authentication(if err != '' { '"${err}"' } else { '' })
	}

	cookies := new_dict()
	for cookie in x.cookies.all() {
		if cookie.domain.ends_with(x.cookies_domain) {
			cookies.set(cookie.name, cookie.value)
		}
	}
	return cookies
}

// pagination emits all pages, or only the one with the number `pnum` if there is one.
fn (mut x Xenforo) pagination(path string, pnum string, callback ?PageFn, params string, emit PageFn) ! {
	base := x.root + path
	mut page := x.request_page(if pnum == '' {
		'${base}/${params}'
	} else {
		'${base}/page-${pnum}${params}'
	})!.text()
	if func := callback {
		func(page)!
	}
	mut num := 1
	for {
		emit(page)!

		if pnum != '' || !page.contains('pageNav-jump--next') {
			return
		}
		num++
		page = x.request_page('${base}/page-${num}${params}')!.text()
	}
}

// pagination_reverse emits all pages, from the last one or the one with the number `pnum` to the first.
fn (mut x Xenforo) pagination_reverse(path string, pnum string, callback ?PageFn, emit PageFn) ! {
	base := x.root + path

	mut url := base + '/page-' + if pnum == '' { '9999' } else { pnum }
	response := x.request_page(url)!
	if pnum == '' && response.history.len == 0 {
		return require_auth('')
	}
	url = response.url.all_before('?')
	mut num := if url.ends_with('/') {
		i64(1)
	} else {
		text.parse_int(url.all_after_last('-'), 1)
	}
	mut page := response.text()

	if func := callback {
		func(page)!
	}
	for {
		emit(page)!

		num--
		if num > 1 {
			url = '${base}/page-${num}'
		} else if num == 1 {
			url = base + '/'
		} else {
			return
		}

		page = x.request_page(url)!.text()
	}
}

fn find(s string, sub string, pos int) !int {
	return text.index(s, sub, pos) or {
		return value.new_error('ValueError', 'substring not found')
	}
}

fn remove_quotes(html string) !string {
	mut content := html
	for content.contains('<blockquote') {
		beg := find(content, '<blockquote', 0)!
		mut end := find(content, '</blockquote', beg)!
		for _ in 0 .. content[beg + 11..end].count('<blockquote') {
			end = find(content, '</blockquote', end + 13)!
		}
		content = content[..beg] + content#[end + 13..]
	}
	return content
}

fn b64decode(val string) !string {
	return util.b64decode(val.replace('-', '+').replace('_', '/'))!
}

// is_decimal is Python's str.isdecimal() of a string that is not empty.
fn is_decimal(s string) bool {
	return s.runes().all(unicodedata.is_decimal(it))
}

// extract_error is the message of an error on a page, or ''.
fn extract_error(html string) string {
	mut msg := text.extr(html, 'blockMessage--error', '</')
	if msg == '' {
		msg = text.extr(html, '"blockMessage"', '</div>')
	}
	return text.unescape(text.strip(msg.all_after('>')))
}

fn parse_post(html string) Value {
	mut extr := text.extract_from(html)

	author := extr.get('data-author="', '"')
	mut id := extr.get('data-content="post-', '"')
	if id == '' {
		id = extr.get('data-content="profile-post-', '"')
	}
	mut author_url := extr.get('itemprop="url" content="', '"')
	if author_url == '' {
		author_url = extr.get('<a href="', '"')
	}
	date := dt.parse_iso(extr.get('datetime="', '"'))
	mut content := extr.get('class="message-body', '<div class="js-selectToQuote')
	if content == '' {
		content = extr.get('class="message-body', '</article>')
	}
	attachments := extr.get('<section class="message-attachments">', '</section>')

	author_slug, _, author_id := text.rpartition(last_segment(author_url), '.')

	if pos := content.index('<div class="bbWrapper') {
		content = content[pos..]
	}

	return dict({
		'author':      v(author)
		'id':          v(id)
		'author_url':  v(author_url)
		'date':        v(date)
		'content':     v(text.strip(content))
		'attachments': v(attachments)
		'author_slug': v(author_slug)
		'author_id':   v(author_id)
	})
}

// page_posts emits the posts of a page.
fn page_posts(page string, reverse bool, emit Emit) ! {
	mut posts := text.extract_iter(page, '<article ', '<footer')
	if reverse {
		posts.reverse_in_place()
	}
	for html in posts {
		emit(parse_post(html))!
	}
}

fn (mut x Xenforo) parse_thread(page string) ! {
	data := x.extract_jsonld(page) or { return }

	path := text.split_html(text.extr(page, 'class="p-breadcrumbs', '</ul>'))
	if path.len == 0 {
		return value.new_error('IndexError', 'list assignment index out of range')
	}

	main := data.get_or('mainEntity', data)
	url := main.get('url').or_(main.get('@id')).or_(v('')).str()

	mut section := main.get('articleSection')
	part := main.get('isPartOf')
	if section.is_none() && part.truthy() {
		section = part.at('name')!
	}

	thread_ := parse_author(main.at('author')!, dict({
		'id':      v(last_segment(url).all_after_last('.'))
		'url':     v(url)
		'title':   main.at('headline')!
		'date':    v(dt.parse_iso(main.at('datePublished')!))
		'tags':    if main.has('keywords') {
			v(main.at('keywords')!.as_str('split')!.split(', '))
		} else {
			value.tuple([])
		}
		'section': section
		'path':    v(path[1..])
	}))
	x.kwdict.set('thread', thread_)

	stats := main.at('interactionStatistic')!
	if stats.is_list() {
		thread_.set('views', stats.idx(0)!.at('userInteractionCount')!)
		thread_.set('posts', stats.idx(1)!.at('userInteractionCount')!)
	} else {
		thread_.set('views', -1)
		thread_.set('posts', stats.at('userInteractionCount')!)
	}
}

fn (mut x Xenforo) parse_album(page string) ! {
	data := x.extract_jsonld(page)!
	main := data.get('mainEntity').or_(data)
	url := main.get('url').or_(main.get('@id')).or_(v('')).str()
	slug, _, id := text.rpartition(last_segment(url), '.')

	album := parse_author(main.at('author')!, dict({
		'id':          v(id)
		'url':         v(url)
		'slug':        v(text.unquote(slug))
		'title':       main.at('headline')!
		'description': main.get('description')
		'date':        v(dt.parse_iso(main.at('dateCreated')!))
	}))
	x.kwdict.set('album', album)

	stats := main.at('interactionStatistic')!
	if stats.is_list() {
		album.set('count', stats.idx(0)!.at('userInteractionCount')!)
		album.set('likes', stats.idx(1)!.at('userInteractionCount')!)
		album.set('views', stats.idx(2)!.at('userInteractionCount')!)
		album.set('comments', stats.idx(3)!.at('userInteractionCount')!)
	}
}

fn (mut x Xenforo) parse_profile(page string) ! {
	user := x.extract_jsonld(page)!
	main := user.at('mainEntity')!
	url := user.get('url').or_(main.get('@id')).or_(v('')).str()
	slug, _, id := text.rpartition(last_segment(url), '.')

	profile := dict({
		'id':          main.get('identifier').or_(v(id))
		'url':         v(url)
		'slug':        v(text.unquote(slug))
		'name':        main.get('name')
		'avatar':      main.get('image')
		'description': main.get('description')
		'date':        v(dt.parse_iso(user.get('dateCreated')))
	})
	x.kwdict.set('profile', profile)

	stats := main.get('interactionStatistic')
	if stats.is_list() {
		profile.set('follows', stats.idx(0)!.at('userInteractionCount')!)
		profile.set('likes', stats.idx(1)!.at('userInteractionCount')!)
	}
}

fn parse_author(author Value, data Value) Value {
	name := author.get('name').or_(v('')).str()
	data.set('author', name)
	url := author.get('url').or_(v('')).str()
	if url != '' {
		slug, _, id := text.rpartition(last_segment(url), '.')
		data.set('author_url', url)
		data.set('author_slug', slug)
		data.set('author_id', id)
	} else {
		data.set('author_url', '')
		data.set('author_slug', text.slugify(value.slice(name, 0, 15)))
		data.set('author_id', value.slice(name, 15))
	}
	return data
}

fn extract_attachments(mut urls [][]string, post Value) ! {
	pattern := re.re(r'(?s)\shref=["' + r"'](.+)")
	for att in text.extract_iter(post.at('attachments')!.str(), '<li', '</li>') {
		m := pattern.search(att) or {
			return value.new_error('TypeError', "'NoneType' object is not subscriptable")
		}
		urls << ['', m.group(1), '', '']
	}
}

fn (x &Xenforo) extract_embeds(mut urls [][]string, post Value, content string) ! {
	for embed in text.extract_iter(content, "data-s9e-mediaembed-iframe='", "'") {
		data := new_dict()
		mut key := value.none_
		for val in util.json_loads(embed)!.iter()! {
			if key.is_none() {
				key = val
			} else {
				data.set_key(key, val)!
				key = value.none_
			}
		}

		src := data.get('src')
		if !src.truthy() {
			x.log.debug(data.str())
			continue
		}

		type_ := data.get('data-s9e-mediaembed')
		frag := src.as_str('find')!.all_after('#')
		prefix := match type_.str() {
			'tiktok' { 'https://www.tiktok.com/@/video/' }
			'reddit' { 'https://embed.reddit.com/r/' }
			'imgur' { 'https://imgur.com/' }
			else { '' }
		}
		if prefix == '' {
			x.log.warning("${post.get('id')}: Unsupported media embed type '${type_}'")
			continue
		}
		urls << ['', '', '', prefix + frag]
	}
}

fn extract_media(url string, file string) (string, Value) {
	name, _, id := text.rpartition(file, '.')
	filename, _, extension := text.rpartition(name, '-')
	return url + 'full', dict({
		'id':        v(id)
		'filename':  v(filename)
		'extension': v(extension)
	})
}

fn (mut x Xenforo) extract_media_ex(url string, file string) !(string, Value) {
	page := x.request_page(url)!.text()

	schema := x.extract_jsonld(page)!
	main := schema.at('mainEntity')!
	stats := main.at('interactionStatistic')!

	name := main.at('name')!
	media := dict({
		'schema':      schema
		'id':          v(file.all_after_last('.'))
		'size':        main.get('contentSize')
		'description': main.get('description')
		'date':        v(dt.parse_iso(main.get('dateCreated')))
		'width':       v(pixels(main.get('width'))!)
		'height':      v(pixels(main.get('height'))!)
	})
	text.nameext_from_name(name.as_str('rpartition')!, media)

	parse_author(main.at('author')!, media)
	ext := main.get('encodingFormat')
	if ext.truthy() {
		media.set('extension', ext)
	}

	if stats.is_list() {
		media.set('views', stats.idx(0)!.at('userInteractionCount')!)
		media.set('likes', stats.idx(1)!.at('userInteractionCount')!)
		media.set('comments', stats.idx(2)!.at('userInteractionCount')!)
	}

	return main.at('contentUrl')!.as_str('endswith')!, media
}

// pixels is the number of a width or height: {"name": "1920 px"}.
fn pixels(size Value) !i64 {
	if !size.truthy() {
		return 0
	}
	return text.parse_int(size.at('name')!.as_str('partition')!.all_before(' '))
}

// require_auth is the error for a page that needs a login. It has the message that the page shows.
fn require_auth(html string) IError {
	return exception.auth_required(['username & password', 'authenticated cookies'],
		resource: ''
		message:  extract_error(html)
	)
}

fn (x &Xenforo) warn_auth() {
	x.log.warning(require_auth('').msg())
}

fn (x &Xenforo) validate(response Value) !bool {
	if obj := response.as_object() {
		if obj is http.Response {
			if obj.status == 403 && obj.content()!.bytestr().contains('>Log in<') {
				return require_auth(obj.text())
			}
		}
	}
	return true
}

struct XenforoPost {
	Xenforo
}

fn (mut x XenforoPost) items() ! {
	post_items(mut x)!
}

fn (mut x XenforoPost) posts(emit Emit) ! {
	path := x.group(-2)
	post_id := x.group(-1)
	url := '${x.root}${path}${post_id}/'
	page := x.request_page(url)!.text()

	pos := page.index('data-content="post-${post_id}"') or { return exception.not_found('post') }
	// upstream's `pos-200` are characters, and count from the end of the page when negative
	html := text.extr_opt(value.slice(page, page[..pos].len_utf8() - 200), '<article ', '<footer')

	x.parse_thread(page)!
	emit(parse_post(html or {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'index'")
	}))!
}

struct XenforoThread {
	Xenforo
}

fn (mut x XenforoThread) items() ! {
	post_items(mut x)!
}

fn (mut x XenforoThread) posts(emit Emit) ! {
	path := x.group(-2)
	pnum := x.group(-1)

	order := x.order_posts()!
	mut params := ''
	mut reverse := false
	if order != '' && order !in ['d', 'r'] {
		params = if order == 's' { '?order=reaction_score' } else { '' }
	} else if x.config('order-posts') == v('reaction') {
		params = '?order=reaction_score'
	} else {
		reverse = true
	}

	emit_page := fn [mut x, reverse, emit] (page string) ! {
		if !x.kwdict.has('thread') {
			x.parse_thread(page)!
		}
		page_posts(page, reverse, emit)!
	}
	if reverse {
		x.pagination_reverse(path, pnum, none, emit_page)!
	} else {
		x.pagination(path, pnum, none, params, emit_page)!
	}
}

struct XenforoForum {
	Xenforo
}

fn (mut x XenforoForum) items() ! {
	extract_threads := re.re(r'(/(?:index\.php\?)?th(?:read[sz]?|ema)/[^"]+)' +
		r'"[^>]+data-xf-init=')

	data := dict({
		'_extractor': v('XenforoThreadExtractor')
	})
	x.pagination(x.group(-2), x.group(-1), none, '', fn [mut x, extract_threads, data] (page string) ! {
		for path in extract_threads.findall(page) {
			x.yield_queue(x.root + text.unquote(path), data)!
		}
	})!
}

struct XenforoMediaUser {
	Xenforo
}

fn (mut x XenforoMediaUser) items() ! {
	mut user := x.group(-3)
	mut pnum := x.group(-2)
	if !x.has_group(-3) {
		user = x.group(-1)
		pnum = ''
	}

	if !x.config('metadata').truthy() {
		slug, _, id := text.rpartition(user, '.')
		x.kwdict.set('author_slug', slug)
		x.kwdict.set('author_id', id)
	}

	x.items_media('${x.group(-4)}media/users/${user}', pnum, none)!
}

struct XenforoMediaAlbum {
	Xenforo
}

fn (mut x XenforoMediaAlbum) items() ! {
	x.items_media(x.group(-3), x.group(-1), fn [mut x] (page string) ! {
		x.parse_album(page)!
	})!
}

struct XenforoMediaCategory {
	Xenforo
}

fn (mut x XenforoMediaCategory) items() ! {
	category, _, id := text.rpartition(x.group(-2), '.')
	x.kwdict.set('mcategory', category)
	x.kwdict.set('mcategory_id', id)
	x.items_media(x.group(-3), x.group(-1), none)!
}

struct XenforoMediaItem {
	Xenforo
}

fn (mut x XenforoMediaItem) items() ! {
	mut url := '${x.root}${x.group(-2)}/'
	mut media := value.none_
	if x.config('metadata').truthy() {
		url, media = x.extract_media_ex(url, x.group(-1))!
	} else {
		url, media = extract_media(url, x.group(-1))
	}
	x.yield_directory(media)!
	x.yield_url(url, media)!
}

struct XenforoProfile {
	Xenforo
}

fn (mut x XenforoProfile) items() ! {
	post_items(mut x)!
}

fn (mut x XenforoProfile) posts(emit Emit) ! {
	path := x.group(-2)
	pnum := x.group(-1)

	reverse := x.order_posts()! in ['d', 'r']
	emit_page := fn [mut x, reverse, emit] (page string) ! {
		if !x.kwdict.has('profile') {
			x.parse_profile(page)!
		}
		page_posts(page, reverse, emit)!
	}
	if reverse {
		x.pagination_reverse(path, pnum, none, emit_page)!
	} else {
		x.pagination(path, pnum, none, '', emit_page)!
	}
}
