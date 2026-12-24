// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cyberdrop.cr/
module cyberdrop

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.lolisafe { Files, LolisafeSite }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?cyberdrop\.(?:cr|me|to)'

// site is what the classes have in common.
const site = Class{
	category:     'cyberdrop'
	basecategory: 'lolisafe'
	archive_fmt:  '{album_id}_{id}'
	root:         'https://cyberdrop.cr'
}

pub const classes = [
	Class{
		...site
		name:          'CyberdropAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album_name} ({album_id})']
		pattern:       base_pattern + '/a/([^/?#]+)'
		example:       'https://cyberdrop.cr/a/ID'
		new:           fn () Site {
			return &CyberdropAlbum{}
		}
	},
	Class{
		...site
		name:        'CyberdropMediaExtractor'
		subcategory: 'media'
		pattern:     base_pattern + '/[ef]/([^/?#]+)'
		example:     'https://cyberdrop.cr/f/ID'
		new:         fn () Site {
			return &CyberdropMedia{}
		}
	},
]

const root_api = 'https://api.cyberdrop.cr'

struct CyberdropAlbum {
	lolisafe.LolisafeAlbum
}

fn (mut x CyberdropAlbum) items() ! {
	items(mut x)!
}

fn items(mut s LolisafeSite) ! {
	mut x := s.base()
	files, data := s.fetch_album(s.album_id)!

	x.yield_directory(data)!
	files(fn [mut x, data] (file Value) ! {
		data.set('num', data.get('num').int() + 1)
		file.update(data)
		text.nameext_from_url(file.at('name')!.str(), file)
		name, _, id := text.rpartition(file.get('filename').str(), '-')
		file.set('name', name)
		file.set('id', id)
		x.yield_url(file.at('url')!.str(), file)!
	})!
}

fn (mut x CyberdropAlbum) fetch_album(album_id string) !(Files, Value) {
	url := '${x.root}/a/${album_id}'
	page := x.request(url)!.text()
	mut extr := text.extract_from(page)

	mut desc := extr.get('property="og:description" content="', '"')
	if desc.starts_with('A privacy-focused censorship-resistant file sharing platform free for everyone.') {
		desc = ''
	}
	extr.get('id="title"', '')

	album := value.dict({
		'album_id':   v(album_id)
		'album_name': v(text.unescape(extr.get('title="', '"')))
		'album_size': v(text.parse_bytes(extr.get('<p class="title">', 'B')))
		'date':       v(dt.parse(extr.get('<p class="title">', '<'), '%d.%m.%Y'))
	})
	desc, _, _ = text.rpartition(desc, ' [R')
	album.set('description', text.unescape(text.unescape(desc))) // double

	file_ids := text.extract_iter(page, 'id="file" href="/f/', '"')
	album.set('count', file_ids.len)
	return x.extract_files(file_ids), album
}

fn (mut x CyberdropAlbum) extract_files(file_ids []string) Files {
	return fn [mut x, file_ids] (emit Emit) ! {
		for file_id in file_ids {
			file := x.file_info(file_id) or {
				x.log.warning('${file_id} (${exception.name(err)}: ${err.msg()})')
				continue
			}
			emit(file)!
		}
	}
}

fn (mut x CyberdropAlbum) file_info(file_id string) !Value {
	url := '${root_api}/api/file/info/${file_id}'
	file := x.request_json(url)!
	auth := x.request_json(file.at('auth_url')!.str())!
	file.set('url', auth.at('url')!)
	return file
}

struct CyberdropMedia {
	CyberdropAlbum
}

fn (mut x CyberdropMedia) items() ! {
	items(mut x)!
}

fn (mut x CyberdropMedia) fetch_album(album_id string) !(Files, Value) {
	return x.extract_files([album_id]), value.dict({
		'album_id':    v('')
		'album_name':  v('')
		'album_size':  v(-1)
		'description': v('')
		'count':       v(1)
	})
}
