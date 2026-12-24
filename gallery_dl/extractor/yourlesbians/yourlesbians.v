// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://yourlesbians.com/
module yourlesbians

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		name:          'YourlesbiansAlbumExtractor'
		category:      'yourlesbians'
		subcategory:   'album'
		directory_fmt: ['{category}', '{title}']
		filename_fmt:  '{num:>03} {filename}.{extension}'
		archive_fmt:   '{title}/{num}'
		root:          'https://yourlesbians.com'
		pattern:       r'(?:https?://)?(?:www\.)?yourlesbians\.com(/album/([^/?#]+)/?)'
		example:       'https://yourlesbians.com/album/SLUG/'
		new:           fn () Site {
			return &YourlesbiansAlbum{}
		}
	},
]

struct YourlesbiansAlbum {
	extractor.GalleryExtractor
mut:
	album string
}

fn (mut x YourlesbiansAlbum) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x YourlesbiansAlbum) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	album_url := extr.get('property="og:url" content="', '"')
	title := value.slice(extr.get('property="og:title" content="', '"'), 0, -8)
	data := value.dict({
		'album_url':       v(album_url)
		'title':           v(text.unescape(text.rstrip(title)))
		'album_thumbnail': v(extr.get('property="og:image" content="', '"'))
		'description':     v(extr.get('property="og:description" content="', '"'))
		'tags':            v(text.split_html(extr.get('tags-row', '</div>'))#[1..])
	})
	if data.get('description').s.ends_with(', right after.') {
		data.set('description', '')
	}
	x.album = extr.get('class="album-inner', '</div>')
	return data
}

fn (mut x YourlesbiansAlbum) images(_ string, emit Emit) ! {
	for url in text.extract_iter(x.album, '<a href="', '"') {
		name := text.rsplit(url, '/', 2)[1] or {
			return value.new_error('IndexError', 'list index out of range')
		}
		filename, _, ext := text.rpartition(name, '.')
		emit(extractor.image(url, value.dict({
			'filename':  v(filename)
			'extension': v(ext)
		})))!
	}
}
