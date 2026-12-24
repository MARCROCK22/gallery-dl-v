// Copyright 2023-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://pixeldrain.com/
module pixeldrain

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?pixeldrain\.(?:com|net)'

// site is what the classes have in common.
const site = Class{
	category:    'pixeldrain'
	archive_fmt: '{id}'
	root:        'https://pixeldrain.com'
}

pub const classes = [
	Class{
		...site
		name:         'PixeldrainFileExtractor'
		subcategory:  'file'
		filename_fmt: '{filename[:230]} ({id}).{extension}'
		pattern:      base_pattern + r'/(?:u|api/file)/(\w+)'
		example:      'https://pixeldrain.com/u/abcdefgh'
		new:          fn () Site {
			return &PixeldrainFile{}
		}
	},
	Class{
		...site
		name:          'PixeldrainAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album[date]:%Y-%m-%d} {album[title]} ({album[id]})']
		filename_fmt:  '{num:>03} {filename[:230]} ({id}).{extension}'
		pattern:       base_pattern + r'/(?:l|api/list)/(\w+)(?:#item=(\d+))?'
		example:       'https://pixeldrain.com/l/abcdefgh'
		new:           fn () Site {
			return &PixeldrainAlbum{}
		}
	},
	Class{
		...site
		name:         'PixeldrainFolderExtractor'
		subcategory:  'folder'
		filename_fmt: '{filename[:230]}.{extension}'
		archive_fmt:  '{path}_{num}'
		pattern:      base_pattern + '/(?:d|api/filesystem)/([^?]+)'
		example:      'https://pixeldrain.com/d/abcdefgh'
		new:          fn () Site {
			return &PixeldrainFolder{}
		}
	},
]

struct Pixeldrain {
	extractor.Extractor
}

fn (mut x Pixeldrain) init() ! {
	api_key := x.config('api-key')
	if api_key.truthy() {
		x.session.auth = http.new_basic_auth('', api_key.str())
	}
}

fn (mut x Pixeldrain) available(file Value) !bool {
	if !file.get('availability').truthy() {
		return true
	}

	x.status |= 1
	x.log.debug(file.get('availability').str())
	x.log.warning("${file.at('name')!}: '${file.at('availability_message')!}'")
	return false
}

struct PixeldrainFile {
	Pixeldrain
}

fn (mut x PixeldrainFile) items() ! {
	url := '${x.root}/api/file/${x.group(0)}'
	file := x.request_json(url + '/info')!

	file.set('url', url + '?download')
	file.set('date', dt.parse_iso(file.at('date_upload')!))

	text.nameext_from_name(file.at('name')!.str(), file)
	x.yield_directory(file)!
	if file.get('availability').truthy() {
		x.status |= 1
		x.log.debug(file.get('availability').str())
		x.log.error("'${file.at('availability_message')!}'")
	} else {
		x.yield_url(file.get('url').str(), file)!
	}
}

struct PixeldrainAlbum {
	Pixeldrain
}

fn (mut x PixeldrainAlbum) items() ! {
	mut url := '${x.root}/api/list/${x.group(0)}'
	album := x.request_json(url)!
	album.set('date', dt.parse_iso(album.at('date_created')!))

	if x.config('zip', v(false)).truthy() {
		x.directory_fmt = ['{category}']
		x.filename_fmt = '{filename[:230]} ({id}).{extension}'
		album.at('files')!
		album.delete('files')
		album.set('count', 1)
		url += '/zip'

		file := value.dict({
			'id':        album.at('id')!
			'url':       v(url)
			'num':       v(0)
			'count':     v(1)
			'name':      v(album.at('title')!.str() + '.zip')
			'date':      album.get('date')
			'album':     album
			'filename':  album.at('title')!
			'extension': v('zip')
		})

		x.yield_directory(file)!
		x.yield_url(url, file)!
		return
	}

	mut files := album.at('files')!.arr()
	album.delete('files')
	album.set('count', album.at('file_count')!)
	album.delete('file_count')
	mut idx := i64(0)
	if x.group(1) != '' {
		idx = text.parse_int(x.group(1))
		files = if idx < files.len { [files[int(idx)]] } else { []Value{} }
	}

	x.yield_directory(value.dict({
		'album': album
	}))!
	for i, file in files {
		if !x.available(file)! {
			continue
		}
		file_url := '${x.root}/api/file/${file.at('id')!}?download'
		file.set('album', album)
		file.set('num', idx + 1 + i)
		file.set('url', file_url)
		file.set('date', dt.parse_iso(file.at('date_upload')!))
		text.nameext_from_name(file.at('name')!.str(), file)
		x.yield_url(file_url, file)!
	}
}

struct PixeldrainFolder {
	Pixeldrain
}

fn (mut x PixeldrainFolder) metadata(data Value) !Value {
	return value.dict({
		'type':        data.at('type')!
		'path':        data.at('path')!
		'name':        data.at('name')!
		'mime_type':   data.at('file_type')!
		'size':        data.at('file_size')!
		'hash_sha256': data.at('sha256_sum')!
		'date':        v(dt.parse_iso(data.at('created')!))
	})
}

fn (mut x PixeldrainFolder) items() ! {
	recursive := x.config('recursive', v(true)).truthy()

	stat := x.request_json('${x.root}/api/filesystem/${x.group(0)}?stat')!

	paths := stat.at('path')!
	path := paths.idx(int(stat.at('base_index')!.to_int()!.int()))!
	mut children := []Value{}
	if path.at('type')!.str() == 'dir' {
		for child in stat.at('children')!.iter()! {
			if child.at('name')!.str() != '.search_index.gz' {
				children << child
			}
		}
	} else {
		children << path
	}

	folder := x.metadata(path)!
	folder.set('id', paths.idx(0)!.at('id')!)

	x.yield_directory(folder)!

	mut num := 0
	for child in children {
		typ := child.at('type')!.str()
		if typ == 'file' {
			num++
			if !x.available(child)! {
				continue
			}
			url := '${x.root}/api/filesystem${child.at('path')!}?attach'
			data := x.metadata(child)!
			data.set('id', folder.get('id'))
			data.set('num', num)
			data.set('url', url)
			data.set('share_url', '${x.root}/d${child.get('path')}')
			filename, _, extension := text.rpartition(child.get('name').str(), '.')
			data.set('filename', filename)
			data.set('extension', extension)
			x.yield_url(url, data)!
		} else if typ == 'dir' {
			if recursive {
				url := '${x.root}/d${child.at('path')!}'
				child.set('_extractor', 'PixeldrainFolderExtractor')
				x.yield_queue(url, child)!
			}
		} else {
			x.log.debug("'${child.get('name')}' is of unknown type (${typ})")
		}
	}
}
