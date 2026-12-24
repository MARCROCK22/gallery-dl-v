// Copyright 2022-2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://catbox.moe/
module catbox

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category: 'catbox'
}

pub const classes = [
	Class{
		...site
		name:          'CatboxAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{album_name} ({album_id})']
		archive_fmt:   '{album_id}_{filename}'
		root:          'https://catbox.moe'
		pattern:       r'(?:https?://)?(?:www\.)?catbox\.moe(/c/[^/?#]+)'
		example:       'https://catbox.moe/c/ID'
		new:           fn () Site {
			return &CatboxAlbum{}
		}
	},
	Class{
		...site
		name:        'CatboxFileExtractor'
		subcategory: 'file'
		archive_fmt: '{filename}'
		pattern:     r'(?:https?://)?(?:files|litter|de)\.catbox\.moe/([^/?#]+)'
		example:     'https://files.catbox.moe/NAME.EXT'
		new:         fn () Site {
			return &CatboxFile{}
		}
	},
]

struct CatboxAlbum {
	extractor.GalleryExtractor
}

fn (mut x CatboxAlbum) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x CatboxAlbum) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	return value.dict({
		'album_id':    v(x.page_url.all_after_last('/'))
		'album_name':  v(text.unescape(extr.get('<h1>', '<')))
		'date':        v(dt.parse(extr.get('<p>Created ', '<'), '%B %d %Y'))
		'description': v(text.unescape(extr.get('<p>', '<')))
	})
}

fn (mut x CatboxAlbum) images(page string, emit Emit) ! {
	for path in text.extract_iter(page, '>https://files.catbox.moe/', '<') {
		emit(extractor.image('https://files.catbox.moe/' + path))!
	}
}

struct CatboxFile {
	extractor.Extractor
}

fn (mut x CatboxFile) items() ! {
	url := text.ensure_http_scheme(x.url)
	file := text.nameext_from_url(url, v({
		'url': url
	}))
	x.yield_directory(file)!
	x.yield_url(url, file)!
}
