// Copyright 2022-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://uploadir.com/
module uploadir

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { v }

pub const classes = [
	Class{
		name:         'UploadirFileExtractor'
		category:     'uploadir'
		subcategory:  'file'
		filename_fmt: '{filename} ({id}).{extension}'
		archive_fmt:  '{id}'
		root:         'https://uploadir.com'
		pattern:      r'(?:https?://)?uploadir\.com/(?:user/)?u(?:ploads)?/([^/?#]+)'
		example:      'https://uploadir.com/u/ID'
		new:          fn () Site {
			return &UploadirFile{}
		}
	},
]

struct UploadirFile {
	extractor.Extractor
mut:
	file_id string
}

fn (mut x UploadirFile) setup() ! {
	x.file_id = x.group(0)
}

fn (mut x UploadirFile) items() ! {
	mut url := '${x.root}/u/${x.file_id}'
	response := x.request(url, method: 'HEAD', allow_redirects: false)!

	data := value.new_dict()
	if 300 <= response.status && response.status < 400 {
		url = response.headers.get('Location') or {
			return value.new_error('KeyError', "'location'")
		}
		mut extr := text.extract_from(x.request(url)!.text())

		name := text.unescape(text.strip(extr.get('<h2>', '</h2>')))
		url = x.root + extr.get('class="form" action="', '"')
		token := extr.get('name="authenticity_token" value="', '"')

		data.set('_http_method', 'POST')
		data.set('_http_data', {
			'authenticity_token': token
			'upload_id':          x.file_id
		})
		text.nameext_from_url(name, data)
	} else {
		hcd := response.headers.get('Content-Disposition') or {
			return value.new_error('AttributeError', "'NoneType' object has no attribute 'partition'")
		}
		_, _, mut name := text.partition(hcd, "filename*=UTF-8''")
		if name == '' {
			name = text.extr(hcd, 'filename="', '"')
		}
		text.nameext_from_url(name, data)
	}

	data.set('id', x.file_id)
	x.yield_directory(data)!
	x.yield_url(url, data)!
}
