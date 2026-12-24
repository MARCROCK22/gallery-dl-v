// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://turbo.cr/
module turbo

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.lolisafe { Files }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:(?:www\.)?turbo(?:vid)?\.cr|saint\d*\.(?:su|pk|cr|to))'

// site is what the classes have in common.
const site = Class{
	category:     'turbo'
	basecategory: 'lolisafe'
	archive_fmt:  '{album_id}_{id}'
	root:         'https://turbo.cr'
}

pub const classes = [
	Class{
		...site
		name:          'TurboAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album_name} ({album_id})']
		pattern:       base_pattern + '/a/([^/?#]+)'
		example:       'https://turbo.cr/a/ID'
		new:           fn () Site {
			return &TurboAlbum{}
		}
	},
	Class{
		...site
		name:        'TurboMediaExtractor'
		subcategory: 'media'
		pattern:     base_pattern + '/(?:embe)?[dv]/([^/?#]+)'
		example:     'https://turbo.cr/embed/ID'
		new:         fn () Site {
			return &TurboMedia{}
		}
	},
]

struct TurboAlbum {
	lolisafe.LolisafeAlbum
}

fn (mut x TurboAlbum) items() ! {
	lolisafe.items(mut x)!
}

fn (mut x TurboAlbum) fetch_album(album_id string) !(Files, Value) {
	url := '${x.root}/a/${album_id}'
	mut extr := text.extract_from(x.request(url)!.text())
	title := extr.get('<h1 ', '<')
	descr := extr.get('<p ', '<')
	tbody := extr.get('id="fileTbody"', '</tbody>')
	headers := v({
		'Referer': url
	})

	mut size := i64(0)
	for bytes in text.extract_iter(tbody, 'data-size="', '"') {
		size += text.parse_int(bytes)
	}
	return x.extract_files(tbody, headers), value.dict({
		'album_id':      v(album_id)
		'album_name':    v(text.unescape(title.all_after('>')))
		'description':   v(text.unescape(descr.all_after('>')))
		'album_size':    v(size)
		'count':         v(tbody.count('data-id='))
		'_http_headers': headers
	})
}

fn (mut x TurboAlbum) extract_files(body string, headers Value) Files {
	return fn [mut x, body, headers] (emit Emit) ! {
		for file in text.extract_iter(body, '<tr', '</tr>') {
			data_id := text.extr(file, 'data-id="', '"')
			data := x.sign(data_id, headers)!
			emit(nameext(data, value.dict({
				'id':            v(data_id)
				'file':          data.get('url')
				'size':          v(text.parse_int(text.extr(file, 'data-size="', '"')))
				'_http_headers': headers
			}))!)!
		}
	}
}

fn (mut x TurboAlbum) sign(data_id string, headers Value) !Value {
	return x.request_json('${x.root}/api/sign?v=${data_id}', headers: headers)!
}

// nameext fills `file` with the filename of the API's `data`.
fn nameext(data Value, file Value) !Value {
	name := data.get('original_filename').or_(data.get('filename'))
	if !name.is_str() {
		return value.new_error('AttributeError', "'${name.type_name()}' object has no attribute 'rpartition'")
	}
	return text.nameext_from_name(name.s, file)
}

struct TurboMedia {
	TurboAlbum
}

fn (mut x TurboMedia) items() ! {
	lolisafe.items(mut x)!
}

fn (mut x TurboMedia) fetch_album(album_id string) !(Files, Value) {
	file := x.extract_file(album_id) or {
		x.log.error('${exception.name(err)}: ${err.msg()}')
		return lolisafe.list_files(new_list()), new_dict()
	}
	return lolisafe.list_files(v([file])), value.dict({
		'album_id':    v('')
		'album_name':  v('')
		'album_size':  v(-1)
		'description': v('')
		'count':       v(1)
	})
}

fn (mut x TurboMedia) extract_file(data_id string) !Value {
	url := '${x.root}/d/${data_id}'
	headers := v({
		'Referer': url
	})
	page := x.request(url)!.text()
	size := text.extr(page, 'id="fileSizeBytes">', '<')
	// upstream searches from the last character on without a "File ID:"
	date, _ := text.extract(page, '<span>', '<', page.index('File ID:') or { page.len - 1 })

	data := x.sign(data_id, headers)!
	return nameext(data, value.dict({
		'id':            v(data_id)
		'file':          data.get('url')
		'size':          v(text.parse_float(size.replace('&#43;', '+'))).to_int()!
		'date':          v(dt.parse_iso(date))
		'_http_headers': headers
	}))!
}
