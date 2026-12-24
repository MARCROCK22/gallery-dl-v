// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://downloads.khinsider.com/
module khinsider

import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		name:          'KhinsiderSoundtrackExtractor'
		async_mode:    true
		browser:       'chrome'
		category:      'khinsider'
		subcategory:   'soundtrack'
		directory_fmt: ['{category}', '{album[name]}']
		archive_fmt:   '{filename}.{extension}'
		root:          'https://downloads.khinsider.com'
		pattern:       r'(?:https?://)?downloads\.khinsider\.com/game-soundtracks/album/([^/?#]+)'
		example:       'https://downloads.khinsider.com/game-soundtracks/album/TITLE'
		new:           fn () Site {
			return &KhinsiderSoundtrack{}
		}
	},
]

// Upstream runs items() in a thread of its own, which can be some requests ahead of the downloads.
// Here, a request is made when its result is needed.
struct KhinsiderSoundtrack {
	extractor.Extractor
}

fn (mut x KhinsiderSoundtrack) items() ! {
	url := '${x.root}/game-soundtracks/album/${x.group(0)}'
	page := x.request(url, encoding: 'utf-8')!.text()
	if !page.contains('Download all songs at once:') {
		return exception.not_found('soundtrack')
	}

	data := x.metadata(page)
	x.yield_directory(data)!

	if x.config('covers', v(false)).truthy() {
		for i, cover_url in x.extract_covers(page) {
			cover := text.nameext_from_url(cover_url, value.dict({
				'url':  v(cover_url)
				'num':  v(i + 1)
				'type': v('cover')
			}))
			cover.update(data)
			x.yield_url(cover_url, cover)!
		}
	}

	x.extract_tracks(page, fn [mut x, data] (track Value) ! {
		track.update(data)
		track.set('type', 'track')
		x.yield_url(track.at('url')!.str(), track)!
	})!
}

fn (mut x KhinsiderSoundtrack) metadata(page string) Value {
	mut extr := text.extract_from(page)
	album := value.new_dict()
	album.set('name', text.unescape(extr.get('<h2>', '<')))
	mut platform := []string{}
	for i, part in text.split_html(extr.get('Platforms: ', '<br>')) {
		if i % 2 == 0 {
			platform << part
		}
	}
	album.set('platform', platform)
	album.set('year', extr.get('Year: <b>', '<'))
	album.set('catalog', extr.get('Catalog Number: <b>', '<'))
	album.set('developer', text.remove_html(extr.get(' Developed by: ', '</')))
	album.set('publisher', text.remove_html(extr.get(' Published by: ', '</')))
	album.set('count', text.parse_int(extr.get('Number of Files: <b>', '<')))
	album.set('size', text.parse_bytes(value.slice(extr.get('Total Filesize: <b>', '<'), 0, -1)))
	album.set('date', extr.get('Date Added: <b>', '<'))
	album.set('type', text.remove_html(extr.get('Album type: <b>', '</b>')))
	album.set('uploader', text.remove_html(extr.get('Uploaded by: ', '</')))
	album.set('description', text.strip(extr.get('<h2>Description</h2>', '<h2>')))
	return value.dict({
		'album': album
	})
}

fn (mut x KhinsiderSoundtrack) extract_tracks(album_page string, emit Emit) ! {
	mut format := x.config('format', v(['mp3']))
	if format.truthy() && format.is_str() {
		format = if format.s == 'all' {
			value.none_
		} else {
			v(text.lower(format.s).split(','))
		}
	}

	songlist := text.extr(album_page, '<table id="songlist">', '</table>')
	for i, path in text.extract_iter(songlist, '="clickable-row album-track-title"><a href="', '"') {
		page := x.request(text.urljoin(x.root, path), encoding: 'utf-8')!.text()
		mut first := value.none_
		mut found := false

		for url in text.extract_iter(page, '<p class="song-format"><a href="', '"') {
			track := text.nameext_from_url(url, value.dict({
				'num': v(i + 1)
				'url': v(url)
			}))
			if first.is_none() {
				first = track
			}
			if !format.truthy() || format.contains(track.at('extension')!) {
				found = true
				emit(track)!
			}
		}
		if !found && !first.is_none() {
			emit(first)!
		}
	}
}

fn (x &KhinsiderSoundtrack) extract_covers(page string) []string {
	return text.extract_iter(page, ' class="albumImage', '</').map(text.unescape(text.extr(it,
		' href="', '"')))
}
