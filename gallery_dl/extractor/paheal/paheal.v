// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://rule34.paheal.net/
module paheal

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category:     'paheal'
	basecategory: 'shimmie2'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	archive_fmt:  '{id}'
	root:         'https://rule34.paheal.net'
}

pub const classes = [
	Class{
		...site
		name:          'PahealTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       r'(?:https?://)?(?:rule34|rule63|cosplay)\.paheal\.net/post/list/([^/?#]+)'
		example:       'https://rule34.paheal.net/post/list/TAG/1'
		new:           fn () Site {
			return &PahealTag{}
		}
	},
	Class{
		...site
		name:        'PahealPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?(?:rule34|rule63|cosplay)\.paheal\.net/post/view/(\d+)'
		example:     'https://rule34.paheal.net/post/view/12345'
		new:         fn () Site {
			return &PahealPost{}
		}
	},
]

// PahealSite is a site whose items() is items().
interface PahealSite {
	Site
mut:
	// get_metadata returns general metadata.
	get_metadata() !Value
	// get_posts emits the data of all relevant posts.
	get_posts(emit Emit) !
}

// Paheal is the base of the paheal extractors.
struct Paheal {
	extractor.Extractor
}

fn items(mut s PahealSite) ! {
	mut x := s.base()
	x.cookies.set('ui-tnc-agreed', 'true', 'rule34.paheal.net')
	data := s.get_metadata()!

	s.get_posts(fn [mut x, data] (post Value) ! {
		post.set('id', text.parse_int(post.get('id')))
		post.set('tags', text.unquote(post.get('tags').s))
		post.set('width', text.parse_int(post.get('width')))
		post.set('height', text.parse_int(post.get('height')))
		post.update(data)
		x.yield_directory(post)!
		x.yield_url(post.get('file_url').s, post)!
	})!
}

fn (mut x Paheal) get_metadata() !Value {
	return value.new_dict()
}

fn (mut x Paheal) extract_post(post_id string) !Value {
	url := '${x.root}/post/view/${post_id}'
	mut extr := text.extract_from(x.request(url)!.text())

	post := value.new_dict()
	tags := extr.get(': ', '<')
	post.set('id', post_id)
	post.set('tags', tags)
	mut file_url := extr.get("id='main_image' src='", "'")
	if file_url == '' {
		file_url = extr.get("<source src='", "'")
	}
	post.set('file_url', file_url)
	post.set('uploader', text.unquote(extr.get("class='username' href='/user/", "'")))
	post.set('date', dt.parse_iso(extr.get("datetime='", "'")))
	post.set('source', text.unescape(text.extr(extr.get('>Source Link<', '</td>'), "href='", "'")))

	dimensions, size, ext := unpack(extr.get('Info</th><td>', '<'), ' // ')!
	width, height, duration := parse_dimensions(dimensions)
	post.set('md5', file_url.all_after_last('/'))
	post.set('size', text.parse_bytes(value.slice(size, 0, -1)))
	post.set('width', width)
	post.set('height', height)
	post.set('duration', duration)
	post.set('filename', '${post_id} - ${tags}')
	post.set('extension', ext)

	return post
}

// unpack is `a, b, c = s.split(sep)`.
fn unpack(s string, sep string) !(string, string, string) {
	parts := s.split(sep)
	if parts.len != 3 {
		return value.new_error('ValueError', if parts.len < 3 {
			'not enough values to unpack (expected 3, got ${parts.len})'
		} else {
			'too many values to unpack (expected 3)'
		})
	}
	return parts[0], parts[1], parts[2]
}

// parse_dimensions splits '1280x720, 12.3s' into width, height and duration.
fn parse_dimensions(dimensions string) (string, string, f64) {
	width, _, rest := text.partition(dimensions, 'x')
	height, _, duration := text.partition(rest, ', ')
	return width, height, text.parse_float(value.slice(duration, 0, -1))
}

// PahealTag is the extractor for images from rule34.paheal.net by search-tags.
struct PahealTag {
	Paheal
mut:
	page_start int = 1
	per_page   int = 70
	extended   bool // extract_data() is extract_data_ex()
}

fn (mut x PahealTag) init() ! {
	if x.config('metadata').truthy() {
		x.extended = true
	}
}

fn (mut x PahealTag) skip_files(num int) !int {
	pages := num / x.per_page
	x.page_start += pages
	return pages * x.per_page
}

fn (mut x PahealTag) items() ! {
	items(mut x)!
}

fn (mut x PahealTag) get_metadata() !Value {
	return value.dict({
		'search_tags': v(text.unquote(x.group(0)))
	})
}

fn (mut x PahealTag) get_posts(emit Emit) ! {
	mut pnum := x.page_start
	base := '${x.root}/post/list/${x.group(0)}/'

	for {
		response := x.request('${base}${pnum}', allow_redirects: false) or {
			if is_404(err) {
				return
			}
			return err
		}
		if response.status >= 300 {
			location := response.headers.get('location') or {
				return value.new_error('KeyError', "'location'")
			}
			post := x.extract_post(location.all_after_last('/')) or {
				if is_404(err) {
					return
				}
				return err
			}
			emit(post)!
			return
		}
		page := response.text()

		pos := page.index("id='image-list'") or { -1 }
		for post in text.extract_iter(page, "<img id='thumb_", 'Only</a>', pos) {
			emit(if x.extended { x.extract_data_ex(post)! } else { x.extract_data(post)! })!
		}

		if !page.contains('>Next<') {
			break
		}
		pnum++
	}
}

fn (mut x PahealTag) extract_data(post string) !Value {
	pid, pos1 := text.extract(post, '', "'")
	info, pos2 := text.extract(post, "title='", "'", pos1)
	url, _ := text.extract(post, "<a href='", "'", pos2)

	tags, data, date := unpack(info, '\n')!
	dimensions, size, ext := unpack(data, ' // ')!
	width, height, duration := parse_dimensions(dimensions)

	return value.dict({
		'id':        v(pid)
		'md5':       v(url.all_after_last('/'))
		'file_url':  v(url)
		'width':     v(width)
		'height':    v(height)
		'duration':  v(duration)
		'tags':      v(text.unescape(tags))
		'size':      v(text.parse_bytes(value.slice(size, 0, -1)))
		'date':      v(dt.parse(date, '%B %d, %Y; %H:%M'))
		'filename':  v('${pid} - ${tags}')
		'extension': v(ext)
	})
}

fn (mut x PahealTag) extract_data_ex(post string) !Value {
	pos := post.index("'") or { return value.new_error('ValueError', 'substring not found') }
	return x.extract_post(post[..pos])!
}

// PahealPost is the extractor for single images from rule34.paheal.net.
struct PahealPost {
	Paheal
}

fn (mut x PahealPost) items() ! {
	items(mut x)!
}

fn (mut x PahealPost) get_posts(emit Emit) ! {
	post := x.extract_post(x.group(0)) or {
		if is_404(err) {
			return
		}
		return err
	}
	emit(post)!
}

fn is_404(err IError) bool {
	exc := exception.get(err) or { return false }
	return exc.status == 404
}
