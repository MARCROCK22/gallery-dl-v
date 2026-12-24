// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://koofr.net/
module koofr

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_list, v }

pub const classes = [
	Class{
		name:          'KoofrSharedExtractor'
		category:      'koofr'
		subcategory:   'shared'
		directory_fmt: ['{category}', '{post[title]} ({post[id]})', '{path:I}']
		filename_fmt:  '{num:>03} {filename} ({hash|id:[:8]}).{extension}'
		archive_fmt:   '{post[id]}_{path:J/}_{hash|id}'
		root:          'https://app.koofr.net'
		pattern:       r'(?:https?://)?(?:(?:app\.)?koofr\.(?:net|eu)/links/([\w-]+)|k00\.fr/(\w+))'
		example:       'https://app.koofr.net/links/UUID'
		new:           fn () Site {
			return &KoofrShared{}
		}
	},
]

struct KoofrShared {
	extractor.Extractor
}

fn (mut x KoofrShared) items() ! {
	mut uuid := x.group(0)
	if x.has_group(1) {
		uuid = x.request_location('https://k00.fr/' + x.group(1), method: 'GET')!.all_after_last('/')
	}

	url := '${x.root}/api/v2/public/links/${uuid}'
	referer := '${x.root}/links/${uuid}'
	password := x.config('password').or_(v('')).str()
	params := v({
		'password': password
	})
	headers := {
		'Referer':         referer
		'X-Client':        'newfrontend'
		'X-Koofr-Version': '2.1'
		'Sec-Fetch-Dest':  'empty'
		'Sec-Fetch-Mode':  'cors'
		'Sec-Fetch-Site':  'same-origin'
	}
	data := x.request_json(url, params: params, headers: headers)!

	root := data.at('file')!
	root.set('path', new_list())
	recursive := root.at('type')!.str() == 'dir' && x.config('recursive', v(true)).truthy()

	post := value.dict({
		'id':    data.at('id')!
		'title': data.at('name')!
		'date':  v(modified(root)!)
	})

	base := '${data.get('publicUrlBase').or_(v(x.root))}/content/links/${uuid}/files/get/'
	http_headers := v({
		'Referer': referer
	})
	mut query := if password != '' { '&password=' + text.escape(password) } else { '' }
	if !recursive {
		query += '&force'
	}

	emit := fn [mut x, post, base, http_headers, query, recursive] (entry Value) ! {
		dir := entry.idx(0)!
		files := entry.idx(1)!
		count := files.len()
		dir.set('post', post)
		dir.set('count', count)
		x.yield_directory(dir)!

		for i, file in files.arr() {
			file.set('num', i + 1)
			file.set('count', count)
			file.set('post', post)
			file.set('date', modified(file)!)
			file.set('_http_headers', http_headers)

			name := file.at('name')!.str()
			text.nameext_from_name(name, file)

			mut path := ''
			if recursive {
				path = if file.get('path').truthy() {
					'${file.get('path').join('/')}/${name}'
				} else {
					name
				}
			}

			x.yield_url('${base}${text.escape(name)}?path=/${text.escape(path)}${query}',
				file)!
		}
	}
	if recursive {
		x.extract_files(root, url + '/bundle', params, headers, emit)!
	} else {
		emit(v([root, v([root])]))!
	}
}

// modified is the date of a file.
fn modified(file Value) !value.DateTime {
	return dt.parse_ts(file.at('modified')!.to_f64()! / 1000)
}

// extract_files emits every directory with a list of its files.
fn (mut x KoofrShared) extract_files(dir Value, url string, params Value, headers map[string]string, emit Emit) ! {
	path := dir.get('path')
	params.set('path', '/' + path.join('/'))

	items := x.request_json(url, params: params, headers: headers)!.at('files')!

	mut dirs := []Value{}
	mut files := []Value{}
	for item in items.iter()! {
		if item.at('type')!.str() == 'dir' {
			sub := path.copy()
			sub.push(item.at('name')!)
			item.set('path', sub)
			dirs << item
		} else {
			item.set('path', path)
			files << item
		}
	}

	emit(v([dir, v(files)]))!
	for sub in dirs {
		x.extract_files(sub, url, params.copy(), headers, emit)!
	}
}
