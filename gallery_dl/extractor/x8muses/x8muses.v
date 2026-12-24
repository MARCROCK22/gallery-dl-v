// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://comics.8muses.com/
module x8muses

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, new_dict, v }

pub const classes = [
	Class{
		name:          '_8musesAlbumExtractor'
		category:      '8muses'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album[path]:I}']
		filename_fmt:  '{page:>03}.{extension}'
		archive_fmt:   '{hash}'
		root:          'https://comics.8muses.com'
		pattern:       r'(?:https?://)?(?:comics\.|www\.)?8muses\.com/(?:porn|comics)/(album/[^?#]+)(\?[^#]+)?'
		example:       'https://comics.8muses.com/porn/album/PATH/TITLE'
		new:           fn () Site {
			return &Album{}
		}
	},
]

// Album is for image albums on comics.8muses.com
struct Album {
	extractor.Extractor
mut:
	path   string
	params string
}

fn (mut x Album) setup() ! {
	x.path = x.group(0)
	x.params = x.group(1)
}

fn (mut x Album) items() ! {
	mut url := x.root + x.path + x.params

	for {
		data := unobfuscate(text.extr(x.request(url)!.text(),
			'id="ractive-public" type="text/plain">', '</script>'))!

		images := data.get('pictures')
		if images.truthy() {
			count := images.len()
			album := x.make_album(data.at('album')!)!
			x.yield_directory(value.dict({
				'album': album
				'count': v(count)
			}))!
			for i, image in images.arr() {
				hash := image.at('publicUri')!
				url = x.root + '/image/fl/' + hash.to_str()!
				x.yield_url(url, value.dict({
					'url':       v(url)
					'page':      v(i + 1)
					'hash':      hash
					'count':     v(count)
					'album':     album
					'extension': v('jpg')
				}))!
			}
		}

		for album in data.get('albums').arr() {
			permalink := album.get('permalink')
			if !permalink.truthy() {
				x.log.debug('Private album')
				continue
			}

			url = x.root + '/comics/album/' + permalink.to_str()!
			x.yield_queue(url, value.dict({
				'url':        v(url)
				'name':       album.at('name')!
				'private':    album.at('isPrivate')!
				'_extractor': v('_8musesAlbumExtractor')
			}))!
		}

		if data.at('page')!.compare(data.at('pages')!)! >= 0 {
			return
		}
		mut path, _, num := text.rpartition(x.path.trim_right('/'), '/')
		if re.re(r'\d+').fullmatch(num) == none {
			path = x.path
		}
		url = '${x.root}${path}/${data.at('page')!.int() + 1}${x.params}'
	}
}

fn (x &Album) make_album(album Value) !Value {
	res := new_dict()
	res.set('id', album.at('id')!)
	res.set('path', album.at('path')!.as_str('split')!.split('/'))
	res.set('title', album.at('name')!)
	res.set('private', album.at('isPrivate')!)
	res.set('url', x.root + '/comics/album/' + album.at('permalink')!.to_str()!)
	res.set('parent', text.parse_int(album.at('parentId')!))
	res.set('views', text.parse_int(album.at('numberViews')!))
	res.set('likes', text.parse_int(album.at('numberLikes')!))
	res.set('date', dt.parse_iso(album.at('updatedAt')!))
	return res
}

fn unobfuscate(data string) !Value {
	mut chars := text.unescape(data.trim('\t\n\r !')).bytes()
	for i, c in chars {
		if c >= `!` && c <= `~` {
			chars[i] = u8(33 + (int(c) + 14) % 94)
		}
	}
	return util.json_loads(chars.bytestr())!
}
