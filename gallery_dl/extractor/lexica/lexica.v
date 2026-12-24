// Copyright 2023-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://lexica.art/
module lexica

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, new_dict, v }

pub const classes = [
	Class{
		name:          'LexicaSearchExtractor'
		category:      'lexica'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   '{id}'
		root:          'https://lexica.art'
		pattern:       r'(?:https?://)?lexica\.art/?\?q=([^&#]+)'
		example:       'https://lexica.art/?q=QUERY'
		new:           fn () Site {
			return &LexicaSearch{}
		}
	},
]

struct LexicaSearch {
	extractor.Extractor
mut:
	query string
	text_ string
}

fn (mut x LexicaSearch) setup() ! {
	x.query = x.group(0)
	x.text_ = text.unquote(x.query).replace('+', ' ')
}

fn (mut x LexicaSearch) items() ! {
	base := 'https://lexica-serve-encoded-images2.sharif.workers.dev/full_jpg/'
	tags := x.text_

	x.posts(fn [mut x, base, tags] (image value.Value) ! {
		id := image.at('id')!
		image.set('filename', id)
		image.set('extension', 'jpg')
		image.set('search_tags', tags)
		x.yield_directory(image)!
		x.yield_url(base + id.to_str()!, image)!
	})!
}

fn (mut x LexicaSearch) posts(emit Emit) ! {
	url := x.root + '/api/infinite-prompts'
	headers := {
		'Accept':  'application/json, text/plain, */*'
		'Referer': '${x.root}/?q=${x.query}'
	}
	json := value.dict({
		'text':       v(x.text_)
		'searchMode': v('images')
		'source':     v('search')
		'cursor':     v(0)
		'model':      v('lexica-aperture-v2')
	})

	for {
		data := x.request_json(url, method: 'POST', headers: headers, json: json)!

		prompts := new_dict()
		for prompt in data.at('prompts')!.iter()! {
			prompts.set_key(prompt.at('id')!, prompt)!
		}

		for image in data.at('images')!.iter()! {
			prompt_id := image.at('promptid')!
			image.set('prompt', prompts.at(prompt_id.hash_key()!)!)
			image.delete('promptid')
			emit(image)!
		}

		cursor := data.get('nextCursor')
		if !cursor.truthy() {
			return
		}

		json.set('cursor', cursor)
	}
}
