// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://readcomiconline.li/
module readcomiconline

import gallery_dl.aes
import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?i)(?:https?://)?(?:www\.)?readcomiconline\.(?:li|to)'

// site is what the classes have in common.
const site = Class{
	category:         'readcomiconline'
	directory_fmt:    ['{category}', '{comic}', '{issue:>03}']
	filename_fmt:     '{comic}_{issue:>03}_{page:>03}.{extension}'
	archive_fmt:      '{issue_id}_{page}'
	root:             'https://readcomiconline.li'
	request_interval: '3.0-6.0'
}

pub const classes = [
	Class{
		...site
		name:        'ReadcomiconlineIssueExtractor'
		subcategory: 'issue'
		enum_key:    'page'
		pattern:     base_pattern + r'(/Comic/[^/?#]+/[^/?#]+\?)([^#]+)'
		example:     'https://readcomiconline.li/Comic/TITLE/Issue-123?id=12345'
		new:         fn () Site {
			return &ReadcomiconlineIssue{}
		}
	},
	Class{
		...site
		name:             'ReadcomiconlineComicExtractor'
		subcategory:      'comic'
		categorytransfer: true
		chapterclass:     'ReadcomiconlineIssueExtractor'
		pattern:          base_pattern + '(/Comic/[^/?#]+/?)\$'
		example:          'https://readcomiconline.li/Comic/TITLE'
		new:              fn () Site {
			return &ReadcomiconlineComic{}
		}
	},
	Class{
		...site
		name:        'ReadcomiconlineTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '(/(Artist|Genre|Publisher|Writer|)/([^/?#]+)(?:/[^/?#]+)?)'
		example:     'https://readcomiconline.li/Artist/NAME'
		new:         fn () Site {
			return &ReadcomiconlineTag{}
		}
	},
]

// detect_captcha makes request() detect and handle redirects to CAPTCHA pages.
fn detect_captcha(mut x extractor.Extractor) {
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		response := x.base_request(url, a)!
		if response.history.len == 0 || !response.url.contains('/AreYouHuman') {
			return response
		}
		if x.config('captcha', v('stop')) == v('wait') {
			x.log.warning('Redirect to \n${response.url}\nVisit this URL in your browser, solve the CAPTCHA, and press ENTER to continue')
			// upstream calls input() without the prompt that it needs
			return value.new_error('TypeError',
				"Extractor.input() missing 1 required positional argument: 'prompt'")
		}
		return exception.abort('Redirect to \n${response.url}\nVisit this URL in your browser and solve the CAPTCHA to continue')
	}
}

struct ReadcomiconlineIssue {
	extractor.GalleryExtractor
mut:
	issue_id Value
}

fn (mut x ReadcomiconlineIssue) init() ! {
	mut base := x.base()
	detect_captcha(mut base)

	params := text.parse_query(x.group(1))
	quality := x.config('quality')

	if quality.is_none() || quality == v('auto') {
		if !params.has('quality') {
			params.set('quality', 'hq')
		}
	} else {
		params.set('quality', quality.str())
	}
	params.set('readType', '0') // force "One page" Reading mode (#7890)

	mut query := []string{}
	for key, val in params.items() {
		query << '${key}=${val}'
	}
	x.page_url += query.join('&')
	x.issue_id = params.get('id')
}

fn (mut x ReadcomiconlineIssue) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x ReadcomiconlineIssue) metadata(page string) !Value {
	comic, pos := text.extract(page, '   - Read\r\n    ', '\r\n')
	iinfo, end := text.extract(page, '    ', '\r\n', pos)
	if end == pos {
		return value.new_error('TypeError', "expected string or bytes-like object, got 'NoneType'")
	}
	m := re.re(r'(?:Issue )?#(\d+)|(.+)').match_(iinfo) or {
		return value.new_error('TypeError', "'NoneType' object is not subscriptable")
	}
	return value.dict({
		'comic':    if pos == 0 { value.none_ } else { v(comic) }
		'issue':    v(if m.group(1) != '' { m.group(1) } else { m.group(2) })
		'issue_id': v(text.parse_int(x.issue_id))
		'lang':     v('en')
		'language': v('English')
	})
}

fn (mut x ReadcomiconlineIssue) images(page string, emit Emit) ! {
	referer := value.dict({
		'_http_headers': v({
			'Referer': x.page_url
		})
	})
	root, mut pos := text.extract(page, "return baeu(l, '", "'")
	_, pos = text.extract(page, "var pth = '", '', pos)
	var, end := text.extract(page, 'var ', "= '", pos)

	replacements := re.re('l = l\\.replace\\(/([^/]+)/g, ["\']([^"\']*)').findall_groups(page)

	parts := if end == pos {
		// upstream's page.split(None)
		text.split_ws(page)
	} else if var == '' {
		return value.new_error('ValueError', 'empty separator')
	} else {
		page.split(var)
	}
	for part in parts#[2..] {
		mut path := text.extr(part, "= '", "'")

		for repl in replacements {
			path = path.replace(repl[0], repl[1])
		}

		emit(extractor.image(baeu(path, root)!, referer))!
	}
}

struct ReadcomiconlineComic {
	extractor.MangaExtractor
}

fn (mut x ReadcomiconlineComic) init() ! {
	mut base := x.base()
	detect_captcha(mut base)
}

fn (mut x ReadcomiconlineComic) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x ReadcomiconlineComic) chapters(page string) ![]Value {
	mut results := []Value{}
	title, pos := text.extract(page, ' class="barTitle">', '<')
	listing, _ := text.extract(page, ' class="listing">', '</table>', pos)

	if pos == 0 {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'rpartition'")
	}
	mut comic, _, _ := text.rpartition(title, 'information')
	comic = text.strip(comic)
	needle := ' title="Read ${comic} '
	comic = text.unescape(comic)

	for item in text.extract_iter(listing, ' href="', ' comic online ') {
		mut url, _, mut issue := text.partition(item, needle)
		url, _, _ = text.rpartition(url, '"')
		issue = issue.trim_string_left('Issue #')
		_, _, issue_id := text.rpartition(url, '=')
		results << extractor.chapter(x.root + url, value.dict({
			'comic':    v(comic)
			'issue':    v(issue)
			'issue_id': v(text.parse_int(issue_id))
			'lang':     v('en')
			'language': v('English')
		}))
	}
	return results
}

struct ReadcomiconlineTag {
	extractor.Extractor
}

fn (mut x ReadcomiconlineTag) setup() ! {
	x.set_category(x.cls.category, text.lower(x.group(1)))
}

fn (mut x ReadcomiconlineTag) init() ! {
	mut base := x.base()
	detect_captcha(mut base)
}

fn (mut x ReadcomiconlineTag) items() ! {
	path, name := x.group(0), x.group(2)
	x.kwdict.set('search_tags', text.unquote(name))

	x.cookies.set('list-view', 'list', x.root[8..])

	base := x.root + '/Comic/'
	data := value.dict({
		'_extractor': v('ReadcomiconlineComicExtractor')
	})
	url := '${x.root}/${path}'
	params := value.dict({
		'page': v(1)
	})

	for {
		page := x.request(url, params: params)!.text()

		for href in text.extract_iter(page, '<a href="/Comic/', '"') {
			if !href.contains('?id=') {
				x.yield_queue(base + href, data)!
			}
		}

		if !page.contains('>&rsaquo; Next <') {
			break
		}
		params.set('page', params.at('page')!.int() + 1)
	}
}

// atob is binascii.a2b_base64(), with Python's names of its errors.
fn atob(s string) ![]u8 {
	return aes.a2b_base64(s) or {
		name := if s.is_pure_ascii() { 'Error' } else { 'ValueError' }
		return value.new_error(name, err.msg())
	}
}

const root_blogspot = 'https://2.bp.blogspot.com'

// https://readcomiconline.li/Scripts/rguard.min.js?v=1.5.4
fn baeu(link string, root_ string) !string {
	root := if root_ == '' { root_blogspot } else { root_ }

	mut url := link.replace('pw_.g28x', 'b')
	url = url.replace('d2pr.x_27', 'h')

	if url.starts_with('https') {
		return url.replace_once(root_blogspot, root)
	}

	mut path, sep, query := text.partition(url, '?')

	contains_s0 := path.contains('=s0')
	path = value.slice(path, 0, if contains_s0 { -3 } else { -6 })
	path = value.slice(path, 15, 33) + value.slice(path, 50) // step1()
	path = value.slice(path, 0, -11) + value.slice(path, -2) // step2()
	path = text.decode_utf8(atob(path)!)!
	path = value.slice(path, 0, 13) + value.slice(path, 17)
	path = value.slice(path, 0, -2) + (if contains_s0 { '=s0' } else { '=s1600' })
	return root + '/' + path + sep + query
}
