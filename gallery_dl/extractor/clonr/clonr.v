// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://clonr.co/
module clonr

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { v }

pub const classes = [
	Class{
		name:          'ClonrFolderExtractor'
		category:      'clonr'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{name} ({id})']
		filename_fmt:  '{num:?/ />02}{filename}.{extension}'
		archive_fmt:   '{id}_{num}'
		root:          'https://clonr.co'
		pattern:       r'(?:https?://)?(?:www\.)?clonr\.co/([^/?#]+)'
		example:       'https://clonr.co/ID'
		new:           fn () Site {
			return &ClonrFolder{}
		}
	},
]

struct ClonrFolder {
	extractor.Extractor
}

fn (mut x ClonrFolder) items() ! {
	data := x.request_json('${x.root}/api/clone/${x.group(0)}')!

	files := data.at('files')!
	data.delete('files')
	data.set('count', files.len())
	x.yield_directory(data)!

	if x.config('zip', v(false)).truthy() {
		data.set('num', 0)
		url := data.at('zip_url')!.str()
		x.yield_url(url, text.nameext_from_url(url, data))!
	} else {
		for i, file in files.iter()! {
			data.set('num', i + 1)
			data.update(file)
			url := file.at('url')!.str()
			text.nameext_from_name(data.at('name')!.str(), data)
			if !data.get('extension').truthy() {
				data.set('extension', text.ext_from_url(url))
			}
			x.yield_url(url, data)!
		}
	}
}
