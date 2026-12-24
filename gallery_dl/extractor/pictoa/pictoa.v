// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://pictoa.com/
module pictoa

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { v }

const base_pattern = r'(?:https?://)?(?:[\w]+\.)?pictoa\.com(?:\.de)?'

// site is what the classes have in common.
const site = Class{
	category:      'pictoa'
	directory_fmt: ['{category}', '{album_id} {album_title}']
	filename_fmt:  '{id}.{extension}'
	archive_fmt:   '{id}'
	root:          'https://pictoa.com'
}

pub const classes = [
	Class{
		...site
		name:        'PictoaImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/albums/(?:[\w-]+-)?(\d+)/(\d+)'
		example:     'https://www.pictoa.com/albums/NAME-12345/12345.html'
		new:         fn () Site {
			return &Image{}
		}
	},
	Class{
		...site
		name:        'PictoaAlbumExtractor'
		subcategory: 'album'
		pattern:     base_pattern + r'/albums/(?:[\w-]+-)?(\d+).html'
		example:     'https://www.pictoa.com/albums/NAME-12345.html'
		new:         fn () Site {
			return &Album{}
		}
	},
]

// Image is for single images from pictoa.com
struct Image {
	extractor.Extractor
}

fn (mut x Image) items() ! {
	album_id, image_id := x.group(0), x.group(1)

	url := '${x.root}/albums/${album_id}/${image_id}.html'
	page := x.request(url)!.text()
	album_title, _, _ := text.rpartition(text.extr(page, 'property="og:title" content="', '"'),
		' #')
	image_url := text.extr(page, 'property="og:image" content="', '"')

	data := value.dict({
		'album_id':    v(album_id)
		'album_title': v(album_title)
		'id':          v(image_id)
		'url':         v(image_url)
	})

	text.nameext_from_url(image_url, data)
	x.yield_directory(data)!
	x.yield_url(image_url, data)!
}

// Album is for image albums from pictoa.com
struct Album {
	extractor.Extractor
}

fn (mut x Album) items() ! {
	album_id := x.group(0)
	mut url := '${x.root}/albums/${album_id}.html'
	mut page := x.request(url)!.text()

	album_data := value.dict({
		'album_id':    v(album_id)
		'album_title': v(text.extr(page, '<h1>', '<'))
		'tags':        v(text.split_html(text.extr(page, '<ol class="related-categories',
			'</ol>'))#[1..])
		'_extractor':  v('PictoaImageExtractor')
	})

	for {
		container := text.extr(page, '<main>', '<span id="flag" >')
		for image_url in text.extract_iter(container, '<a rel="nofollow" href="', '"') {
			x.yield_queue(image_url, album_data)!
		}

		url = text.extr(page, '<link rel="next" href="', '"')
		if url == '' {
			break
		}
		page = x.request(url)!.text()
	}
}
