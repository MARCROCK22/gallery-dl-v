// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://thefap.net/
module thefap

import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { v }

const base_pattern = r'(?:https?://)?(?:www\.)?thefap\.net'

// site is what the classes have in common.
const site = Class{
	category:      'thefap'
	directory_fmt: ['{category}', '{model_name} ({model_id})']
	filename_fmt:  '{model}_{num:>03}.{extension}'
	archive_fmt:   '{model_id}_{filename}'
	root:          'https://thefap.net'
}

pub const classes = [
	Class{
		...site
		name:        'ThefapPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'(/([^/?#]+)-(\d+)/([^/?#]+)/i(\d+))'
		example:     'https://thefap.net/MODEL-12345/KIND/i12345'
		new:         fn () Site {
			return &ThefapPost{}
		}
	},
	Class{
		...site
		name:        'ThefapModelExtractor'
		subcategory: 'model'
		pattern:     base_pattern + r'/([^/?#]+)-(\d+)'
		example:     'https://thefap.net/MODEL-12345/'
		new:         fn () Site {
			return &ThefapModel{}
		}
	},
]

// Thefap is the base of the thefap extractors.
struct Thefap {
	extractor.Extractor
}

fn (x &Thefap) normalize_url(src string) string {
	mut url := text.strip(src)
	if url.contains('?w=') {
		url = url.all_before_last('?')
	} else if url.ends_with(':small') {
		url = url[..url.len - 6] + ':orig'
	}
	if url.starts_with('//') {
		url = 'https:' + url
	} else if url.starts_with('/') {
		url = x.root + url
	}
	return url
}

struct ThefapPost {
	Thefap
}

fn (mut x ThefapPost) items() ! {
	path, model, model_id, kind, post_id := x.group(0), x.group(1), x.group(2), x.group(3), x.group(4)

	mut page := x.request(x.root + path)!.text()
	if page.contains('Not Found') {
		return exception.not_found('post')
	}

	mut model_name := text.extr(page, '<title>', ' / ')
	if model_name != '' {
		model_name = text.unescape(model_name)
	} else {
		model_name = text.unquote(model).replace('.', ' ')
	}

	data := value.dict({
		'model':         v(model)
		'model_id':      v(text.parse_int(model_id))
		'model_name':    v(model_name)
		'kind':          v(kind)
		'post_id':       v(text.parse_int(post_id))
		'_http_headers': value.dict({
			'Referer': value.none_
		})
	})
	x.yield_directory(data)!

	data.set('num', 0)
	header := page.index('</header>') or {
		return value.new_error('ValueError', 'substring not found')
	}
	page, _ = text.extract(page, '\n</div>', '\n<!---->', header)
	mut num := 0
	for src in text.extract_iter(page, '<img src="', '"') {
		url := x.normalize_url(src)
		if url != '' {
			num++
			data.set('num', num)
			x.yield_url(url, text.nameext_from_url(url, data))!
		}
	}
}

struct ThefapModel {
	Thefap
}

fn (mut x ThefapModel) items() ! {
	model, model_id := x.group(0), x.group(1)

	url := '${x.root}/${model}-${model_id}/'
	mut page := x.request(url)!.text()

	if !page.contains('id="content"') {
		return exception.not_found('model')
	}

	mut model_name := text.extr(page, '<h2', '</h2>')
	if model_name != '' {
		model_name = text.unescape(model_name.all_after_first('>'))
	} else {
		model_name = text.unquote(model).replace('.', ' ')
	}

	data := value.dict({
		'model':         v(model)
		'model_id':      v(text.parse_int(model_id))
		'model_name':    v(model_name)
		'_http_headers': value.dict({
			'Referer': value.none_
		})
	})
	x.yield_directory(data)!

	base := '${x.root}/ajax/model/${model_id}/page-'
	headers := {
		'X-Requested-With': 'XMLHttpRequest'
		'Sec-Fetch-Dest':   'empty'
		'Sec-Fetch-Mode':   'cors'
		'Sec-Fetch-Site':   'same-origin'
	}

	page = text.extr(page, '<div id="content"', '<div id="showmore"')
	mut imgs := text.extract_iter(page, 'data-src="', '"')
	mut pnum := 1
	mut num := 0
	data.set('num', num)

	for {
		for src in imgs {
			file_url := x.normalize_url(src)
			if file_url != '' {
				num++
				data.set('num', num)
				x.yield_url(file_url, text.nameext_from_url(file_url, data))!
			}
		}

		pnum++
		page = x.request(base + pnum.str(), headers: headers)!.text()
		if page == '' {
			break
		}
		imgs = text.extract_iter(page, '<img src="', '"')
	}
}
