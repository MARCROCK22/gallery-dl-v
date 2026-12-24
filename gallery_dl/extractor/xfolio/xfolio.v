// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://xfolio.jp/
module xfolio

import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?xfolio\.jp(?:/[^/?#]+)?'

// site is what the classes have in common.
const site = Class{
	category:         'xfolio'
	directory_fmt:    ['{category}', '{creator_slug}', '{work_id}']
	filename_fmt:     '{work_id}_{image_id}.{extension}'
	archive_fmt:      '{work_id}_{image_id}'
	root:             'https://xfolio.jp'
	cookies_domain:   '.xfolio.jp'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'XfolioWorkExtractor'
		subcategory: 'work'
		pattern:     base_pattern + r'/portfolio/([^/?#]+)/works/(\d+)'
		example:     'https://xfolio.jp/portfolio/USER/works/12345'
		new:         fn () Site {
			return &XfolioWork{}
		}
	},
	Class{
		...site
		name:        'XfolioUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/portfolio/([^/?#]+)(?:/works)?/?(?:$|\?|#)'
		example:     'https://xfolio.jp/portfolio/USER'
		new:         fn () Site {
			return &XfolioUser{}
		}
	},
	Class{
		...site
		name:        'XfolioSeriesExtractor'
		subcategory: 'series'
		pattern:     base_pattern + r'/portfolio/([^/?#]+)/series/(\d+)'
		example:     'https://xfolio.jp/portfolio/USER/series/12345'
		new:         fn () Site {
			return &XfolioSeries{}
		}
	},
]

// Xfolio is the base of the xfolio extractors.
struct Xfolio {
	extractor.Extractor
mut:
	logged_in ?bool // none when upstream has no attribute of this name
}

// Shared is what upstream keeps in the class XfolioExtractor itself.
@[heap]
struct Shared {
mut:
	initialized bool // whether _init() has replaced itself
}

const shared_state = &Shared{}

// WorkSite is a site whose items() is work_items().
interface WorkSite {
	Site
mut:
	works(emit Emit) !
}

fn (mut x Xfolio) init() ! {
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		return x.checked_request(url, a)!
	}

	mut shared_ := unsafe { shared_state }
	if shared_.initialized {
		return
	}
	shared_.initialized = true
	if x.cookies_check(['xfolio_session']) {
		x.logged_in = true
	} else {
		x.log.error("'xfolio_session' cookie required")
		x.logged_in = false
	}
}

// work_items is XfolioExtractor.items().
fn work_items(mut s WorkSite) ! {
	mut x := s.base()
	data := value.dict({
		'_extractor': v('XfolioWorkExtractor')
	})
	s.works(fn [mut x, data] (work Value) ! {
		x.yield_queue(work.str(), data)!
	})!
}

// checked_request is XfolioExtractor.request().
fn (mut x Xfolio) checked_request(url string, a RequestArgs) !&http.Response {
	response := x.base_request(url, a)!

	if response.url.contains('/system/recaptcha') {
		return exception.abort('Bot check / CAPTCHA page')
	}

	return response
}

struct XfolioWork {
	Xfolio
}

fn (mut x XfolioWork) items() ! {
	creator, work_id := x.group(0), x.group(1)
	url := '${x.root}/portfolio/${creator}/works/${work_id}'
	html := x.request(url)!.text()

	work := x.extract_data(html)
	files := x.extract_files(html, work)!
	work.set('count', files.len)

	x.yield_directory(work)!
	for i, file in files {
		work.set('num', i + 1)
		file.update(work)
		x.yield_url(file.at('url')!.str(), file)!
	}
}

fn (mut x XfolioWork) extract_data(html string) Value {
	mut extr := text.extract_from(html)
	title, _, _ := text.rpartition(extr.get('property="og:title" content="', '"'), ' - ')
	return value.dict({
		'title':           v(text.unescape(title))
		'description':     v(text.unescape(extr.get('property="og:description" content="', '"')))
		'creator_id':      v(extr.get(' data-creator-id="', '"'))
		'creator_userid':  v(extr.get(' data-creator-user-id="', '"'))
		'creator_name':    v(extr.get(' data-creator-name="', '"'))
		'creator_profile': v(text.unescape(extr.get(' data-creator-profile="', '"')))
		'series_id':       v(extr.get('/series/', '"'))
		'creator_slug':    v(x.group(0))
		'work_id':         v(x.group(1))
	})
}

fn (mut x XfolioWork) extract_files(html string, work Value) ![]Value {
	work_id := work.at('work_id')!.str()

	logged_in := x.logged_in or {
		return value.new_error('AttributeError', "'${x.name}' object has no attribute '_logged_in'")
	}
	if logged_in && x.config('fullsize', v(true)).truthy() {
		if pos := html.index('-fullscale_download_') {
			purchased, _ := text.extract(html, 'data-is-purchased="', '"', pos)
			if purchased == '1' {
				return [
					value.dict({
						'url':       v('${x.root}/user_asset.php?id=${work_id}&type=work_zip')
						'extension': v('zip')
						'image_id':  v(0)
					}),
				]
			}
		}
	}

	mut files := []Value{}
	for img in text.extract_iter(html, 'class="article__wrap_img', '</div>') {
		mut image_id := text.extr(img, '/fullscale_image?image_id=', '&')
		mut url := ''
		mut ext := ''
		mut headers := value.none_
		if image_id != '' {
			ext = 'jpg'
			url = '${x.root}/user_asset.php?id=${image_id}&work_id=${work_id}&work_image_id=${image_id}&type=work_image'
			// upstream has a comma behind the dict, which makes a tuple of it
			headers = value.tuple([
				v({
					'Referer': '${x.root}/fullscale_image?image_id=${image_id}&work_id=${work_id}'
				}),
			])
		} else {
			url = text.extr(img, ' src="', '"')
			if url == '' {
				x.log.debug(html)
				x.log.warning('${work_id}: Failed to find image')
				continue
			}
			parts := url.split_nth('/', 6)
			image_id = parts#[-2..-1][0] or {
				return value.new_error('IndexError', 'list index out of range')
			}
			url = text.unescape(url)
			ext = text.ext_from_url(url)
			headers = v({
				'Referer':        x.root + '/'
				'Sec-Fetch-Dest': 'image'
				'Sec-Fetch-Mode': 'no-cors'
				'Sec-Fetch-Site': 'same-site'
			})
		}

		files << value.dict({
			'image_id':      v(image_id)
			'url':           v(url)
			'extension':     v(ext)
			'_http_headers': headers
		})
	}
	return files
}

struct XfolioUser {
	Xfolio
}

fn (mut x XfolioUser) items() ! {
	work_items(mut x)!
}

fn (mut x XfolioUser) works(emit Emit) ! {
	mut url := '${x.root}/portfolio/${x.group(0)}/works'

	for {
		html := x.request(url)!.text()

		for item in text.extract_iter(html, '<div class="postItem', '</div>') {
			emit(v(text.extr(item, ' href="', '"')))!
		}

		pager := text.extr(html, ' class="pager__list_next', '</li>')
		url = text.extr(pager, ' href="', '"')
		if url == '' {
			return
		}
		url = text.unescape(url)
	}
}

struct XfolioSeries {
	Xfolio
}

fn (mut x XfolioSeries) items() ! {
	work_items(mut x)!
}

fn (mut x XfolioSeries) works(emit Emit) ! {
	creator, series_id := x.group(0), x.group(1)
	url := '${x.root}/portfolio/${creator}/series/${series_id}'
	html := x.request(url)!.text()

	for item in text.extract_iter(html, 'class="listWrap--title">', '</a>') {
		emit(v(text.extr(item, ' href="', '"')))!
	}
}
