// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imgpile.com/
module imgpile

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?imgpile\.com'

// site is what the classes have in common.
const site = Class{
	category:      'imgpile'
	directory_fmt: ['{category}', '{post[author]}', '{post[title]} ({post[id_slug]})']
	archive_fmt:   '{post[id_slug]}_{id}'
	root:          'https://imgpile.com'
}

pub const classes = [
	Class{
		...site
		name:        'ImgpilePostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/p/(\w+)'
		example:     'https://imgpile.com/p/AbCdEfG'
		new:         fn () Site {
			return &ImgpilePost{}
		}
	},
	Class{
		...site
		name:        'ImgpileUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/u/([^/?#]+)'
		example:     'https://imgpile.com/u/USER'
		new:         fn () Site {
			return &ImgpileUser{}
		}
	},
]

struct ImgpilePost {
	extractor.Extractor
}

fn (mut x ImgpilePost) items() ! {
	post_id := x.group(0)
	page := x.request('${x.root}/p/${post_id}')!.text()
	mut extr := text.extract_from(page)

	post := value.dict({
		'id_slug': v(post_id)
		'title':   v(text.unescape(extr.get('<title>', ' - imgpile<')))
		'id':      v(text.parse_int(extr.get('data-post-id="', '"')))
		'author':  v(extr.get('/u/', '"'))
		'score':   v(text.parse_int(text.remove_html(extr.get('class="post-score">', '</'))))
		'views':   v(text.parse_int(extr.get('class="meta-value">', '<').replace(',', '')))
		'tags':    v(text.split_html(extr.get(' <!-- Tags -->', '<!-- "')))
	})

	files := extract_files(mut extr)
	post.set('count', files.len)
	data := value.dict({
		'post':  post
		'count': v(files.len)
	})

	x.yield_directory(data)!
	for i, file in files {
		data.set('num', i + 1)
		data.update(file)
		url := file.get('url').str()
		x.yield_url(url, text.nameext_from_url(url, data))!
	}
}

fn extract_files(mut extr text.ExtractFrom) []Value {
	mut files := []Value{}

	for {
		media := extr.get('lass="post-media', '</div>')
		if media == '' {
			break
		}
		files << value.dict({
			'id_slug': v(text.extr(media, 'data-id="', '"'))
			'id':      v(text.parse_int(text.extr(media, 'data-media-id="', '"')))
			'url':     v('http' + text.extr(media, '<a href="http', '"'))
		})
	}
	return files
}

struct ImgpileUser {
	extractor.Extractor
}

fn (mut x ImgpileUser) items() ! {
	mut url := x.root + '/api/v1/posts'
	mut params := v({
		'limit':      '100'
		'sort':       'latest'
		'period':     'all'
		'visibility': 'public'
		'username':   x.group(0)
	})
	headers := {
		'Accept':         'application/json'
		//  'Referer':      'https://imgpile.com/u/USER'
		'Content-Type':   'application/json'
		//  'X-CSRF-TOKEN': ''
		'Sec-Fetch-Dest': 'empty'
		'Sec-Fetch-Mode': 'cors'
		'Sec-Fetch-Site': 'same-origin'
	}

	base := x.root + '/p/'
	for {
		data := x.request_json(url, params: params, headers: headers)!

		if !params.is_none() {
			params = value.none_
			x.kwdict.set('total', data.at('meta', 'total')!)
		}

		for item in data.at('data')!.iter()! {
			item.set('_extractor', 'ImgpilePostExtractor')
			x.yield_queue(base + item.at('slug')!.str(), item)!
		}

		next := data.at('links')!.get('next')
		if !next.truthy() {
			return
		}
		url = next.str()
	}
}
