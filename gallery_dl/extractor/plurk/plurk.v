// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.plurk.com/
module plurk

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	filename_fmt:     '{plurk_id}_{num}.{extension}'
	directory_fmt:    ['{category}', '{user_id}']
	archive_fmt:      '{plurk_id}_{num}'
	category:         'plurk'
	root:             'https://www.plurk.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'PlurkTimelineExtractor'
		subcategory: 'timeline'
		pattern:     r'(?:https?://)?(?:www\.)?plurk\.com/(?!p/)([^/?#]+)'
		example:     'https://www.plurk.com/USER'
		new:         fn () Site {
			return &Timeline{}
		}
	},
	Class{
		...site
		name:        'PlurkPostExtractor'
		subcategory: 'post'
		pattern:     r'(?:https?://)?(?:www\.)?plurk\.com/p/([^/?#]+)'
		example:     'https://www.plurk.com/p/12345'
		new:         fn () Site {
			return &Post{}
		}
	},
]

const new_date = re.re(r'new Date\(([^)]+)\)')

const internal = [
	'https://images.plurk.com/',
	'https://imgs.plurk.com/',
	'http://images.plurk.com/',
	'http://imgs.plurk.com/',
]

// Plurk is the base of the plurk extractors.
struct Plurk {
	extractor.Extractor
mut:
	num int
}

// plurk_items sends the files of a 'plurk' object, and of its comments with the option for them: the
// loop of upstream's items().
fn (mut x Plurk) plurk_items(plurk Value) ! {
	if !x.config('replurk', v(false)).truthy() && plurk.get('replurked').truthy() {
		return
	}
	plurk.set('plurk_id_base36', util.b36encode(u64(plurk.get('plurk_id').int())))
	plurk.set('date', dt.parse(plurk.get('posted'), '%a, %d %b %Y %H:%M:%S %Z'))
	if plurk.get('last_edited').truthy() {
		plurk.set('date_edited', dt.parse(plurk.get('last_edited'), '%a, %d %b %Y %H:%M:%S %Z'))
	}
	plurk.pop('favorers')
	plurk.pop('replurkers')

	x.num = 1
	x.yield_directory(plurk)!
	x.content_items(plurk, plurk)!
	if x.config('comments', v(false)).truthy() {
		x.comments(plurk, fn [mut x, plurk] (comment Value) ! {
			x.content_items(comment, plurk)!
		})!
	}
}

// content_items sends the files in the text of a 'plurk' or of one of its comments.
fn (mut x Plurk) content_items(obj Value, plurk Value) ! {
	external := x.config('external', v(false)).truthy()
	for url in urls(obj)! {
		data := plurk.copy()
		data.set('num', x.num)
		if internal.any(url.starts_with(it)) {
			x.yield_url(url, text.nameext_from_url(url, data))!
			x.num++
		} else if external {
			text.nameext_from_url(url, data)
			x.yield_queue(url, data)!
			x.num++
		}
	}
}

// urls extracts URLs from a 'plurk' object
fn urls(obj Value) ![]string {
	return text.extract_iter(obj.at('content')!.str(), ' href="', '"')
}

// comments emits a 'plurk's comments
fn (mut x Plurk) comments(plurk Value, emit Emit) ! {
	url := 'https://www.plurk.com/Responses/get'
	data := value.dict({
		'plurk_id': plurk.at('id')!
		'count':    v('200')
	})
	headers := {
		'X-Requested-With': 'XMLHttpRequest'
	}

	for {
		info := x.request_json(url, method: 'POST', headers: headers, data: data)!
		for comment in info.at('responses')!.iter()! {
			emit(comment)!
		}
		has_newer := info.at('has_newer')!
		if !has_newer.truthy() {
			return
		} else if has_newer.compare(v(200))! < 0 {
			data.at('count')!
			data.delete('count')
		}
		data.set('from_response_id',
			info.at('responses')!.idx(-1)!.at('id')!.to_int()!.int() + 1)
	}
}

fn load(data string) !Value {
	if data == '' {
		return exception.not_found('user')
	}
	return value.json_loads(new_date.sub(r'\1', data))!
}

// Timeline is for a plurk timeline
struct Timeline {
	Plurk
}

fn (mut x Timeline) items() ! {
	x.plurks(fn [mut x] (plurk Value) ! {
		x.plurk_items(plurk)!
	})!
}

fn (mut x Timeline) plurks(emit Emit) ! {
	page_url := '${x.root}/${x.group(0)}'
	page := x.request(page_url)!.text()
	info, _ := text.extract_all(page, [['user_id', '"page_user": {"id":', ','],
		['plurks', '_PLURKS = ', ';\n']])
	mut plurks := load(info.get('plurks').or_(v('')).str())!

	headers := {
		'Referer':          page_url
		'X-Requested-With': 'XMLHttpRequest'
	}
	data := value.dict({
		'user_id': v(text.strip(info.get('user_id').as_str('strip')!))
	})
	url := 'https://www.plurk.com/TimeLine/getPlurks'

	for plurks.truthy() {
		for plurk in plurks.iter()! {
			emit(plurk)!
		}

		offset := dt.parse(plurks.idx(-1)!.at('posted')!, '%a, %d %b %Y %H:%M:%S %Z')
		data.set('offset', offset.strftime('%Y-%m-%dT%H:%M:%S.000Z'))
		plurks = x.request_json(url, method: 'POST', headers: headers, data: data)!.at('plurks')!
	}
}

// Post is for a plurk post
struct Post {
	Plurk
}

fn (mut x Post) items() ! {
	x.plurk_items(x.plurk()!)!
}

fn (mut x Post) plurk() !Value {
	page := x.request('${x.root}/p/${x.group(0)}')!.text()
	user, pos := text.extract(page, ' GLOBAL=', '\n')
	plurk, _ := text.extract(page, 'plurk =', ';\n', pos)

	data := load(plurk)!
	if page_user := load_user(user) {
		data.set('user', page_user)
	} else {
		x.log.warning("${x.group(0)}: Failed to extract 'user' data")
	}
	return data
}

fn load_user(user string) !Value {
	return load(user)!.at('page_user')!
}
