// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for lolisafe/chibisafe instances
module lolisafe

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const family = extractor.new_family('lolisafe', [])

pub const classes = [
	Class{
		name:          'LolisafeAlbumExtractor'
		subcategory:   'album'
		basecategory:  'lolisafe'
		directory_fmt: ['{category}', '{album_name} ({album_id})']
		archive_fmt:   '{album_id}_{id}'
		family:        family
		pattern:       '/a/([^/?#]+)'
		example:       'https://xbunkr.com/a/ID'
		new:           fn () Site {
			return &LolisafeAlbum{}
		}
	},
]

// Files emits the files of an album.
// V bug: https://github.com/vlang/v/issues/35888 (`Emit` without its module)
pub type Files = fn (emit value.Emit) !

// list_files are the files of a list.
pub fn list_files(files Value) Files {
	return fn [files] (emit Emit) ! {
		for file in files.iter()! {
			emit(file)!
		}
	}
}

// LolisafeSite is a site whose items() is lolisafe.items().
pub interface LolisafeSite {
	Site
mut:
	album_id string
	// fetch_album returns the files of an album, and its metadata.
	fetch_album(album_id string) !(Files, Value)
}

// LolisafeAlbum is embedded in the struct of a site that works like lolisafe.
pub struct LolisafeAlbum {
	extractor.Extractor
pub mut:
	album_id string
}

pub fn (mut x LolisafeAlbum) setup() ! {
	x.album_id = x.group(-1)
}

pub fn (mut x LolisafeAlbum) init() ! {
	domain := x.config('domain')
	if domain.is_str() && domain.s == 'auto' {
		x.root = text.root_from_url(x.url)
	} else if domain.truthy() {
		x.root = text.ensure_http_scheme(domain.str())
	}
}

pub fn (mut x LolisafeAlbum) items() ! {
	items(mut x)!
}

// items is LolisafeAlbumExtractor.items().
pub fn items(mut s LolisafeSite) ! {
	mut x := s.base()
	files, data := s.fetch_album(s.album_id)!

	x.yield_directory(data)!
	files(fn [mut x, data] (file Value) ! {
		data.set('num', data.get('num').int() + 1)
		url := file.at('file')!.str()
		file.update(data)

		if !file.has('extension') {
			text.nameext_from_url(url, file)
		}

		if file.has('name') {
			name := file.get('name').str()
			stem, _, _ := text.rpartition(name, '.')
			file.set('name', if stem != '' { stem } else { name })
			_, sep, fid := text.rpartition(file.at('filename')!.str(), '-')
			if sep == '' || fid.len_utf8() == 12 {
				if !file.has('id') {
					file.set('id', '')
				}
				file.set('filename', file.get('name'))
			} else {
				file.set('id', fid)
				file.set('filename', '${file.get('name')}-${fid}')
			}
		} else if file.has('id') {
			file.set('name', file.at('filename')!)
			if file.get('filename') != file.get('id') {
				file.set('filename', '${file.get('name')}-${file.get('id')}')
			}
		} else {
			name, _, id := text.rpartition(file.at('filename')!.str(), '-')
			file.set('name', name)
			file.set('id', id)
		}

		x.yield_url(url, file)!
	})!
}

pub fn (mut x LolisafeAlbum) fetch_album(album_id string) !(Files, Value) {
	url := '${x.root}/api/album/get/${album_id}'
	data := x.request_json(url)!

	return list_files(data.at('files')!), value.dict({
		'album_id':   v(x.album_id)
		'album_name': v(text.unescape(data.at('title')!.str()))
		'count':      data.at('count')!
	})
}
