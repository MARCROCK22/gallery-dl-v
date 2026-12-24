// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://lightroom.adobe.com/
module lightroom

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'LightroomGalleryExtractor'
		category:      'lightroom'
		directory_fmt: ['{category}', '{user}', '{title}']
		filename_fmt:  '{num:>04}_{id}.{extension}'
		archive_fmt:   '{id}'
		pattern:       r'(?:https?://)?lightroom\.adobe\.com/shares/([0-9a-f]+)'
		example:       'https://lightroom.adobe.com/shares/0123456789abcdef'
		new:           fn () Site {
			return &LightroomGallery{}
		}
	},
]

struct LightroomGallery {
	extractor.Extractor
mut:
	href string
}

fn (mut x LightroomGallery) setup() ! {
	x.href = x.group(0)
}

fn (mut x LightroomGallery) items() ! {
	// Get config
	response := x.request('https://lightroom.adobe.com/shares/' + x.href)!
	album := util.json_loads(text.extr(response.text(), 'albumAttributes: ', '\n'))!

	x.images(album, fn [mut x] (img Value) ! {
		url := img.at('url')!.str()
		x.yield_directory(img)!
		x.yield_url(url, text.nameext_from_url(url, img))!
	})!
}

fn (x &LightroomGallery) metadata(album Value) !Value {
	payload := album.at('payload')!
	story := payload.get('story')
	name := payload.at('name')!
	return value.dict({
		'gallery_id': v(x.href)
		'user':       story.get_or('author', '')
		'title':      story.get_or('title', name)
	})
}

fn (mut x LightroomGallery) images(album Value, emit Emit) ! {
	album_md := x.metadata(album)!
	mut base_url := album.at('base')!.str()
	mut next_url := album.at('links', '/rels/space_album_images_videos', 'href')!
	mut num := 1

	for next_url.truthy() {
		page := x.request(base_url + next_url.str())!.text()
		// skip 1st line as it's a JS loop
		pos := page.index('\n') or {
			return value.new_error('ValueError', 'substring not found')
		}
		data := util.json_loads(page[pos + 1..])!

		base_url = data.at('base')!.str().replace_once('//photos.adobe.io/v2/',
			'//lightroom.adobe.com/v2c/')
		for res in data.at('resources')!.iter()! {
			mut img_url := value.none_
			mut img_size := i64(0)
			for key, val in res.at('asset', 'links')!.items() {
				if !key.starts_with('/rels/rendition_type/') {
					continue
				}
				size := text.parse_int(key.all_after_last('/'))
				if size > img_size {
					img_size = size
					img_url = val.at('href')!
				}
			}

			if img_url.truthy() {
				id := res.at('asset', 'id')!
				img := value.dict({
					'id':  id
					'num': v(num)
					'url': v(base_url + img_url.str())
				})
				img.update(album_md)
				emit(img)!
				num++
			}
		}
		next_url = data.at('links', 'next', 'href') or {
			if value.error_name(err) != 'KeyError' {
				return err
			}
			value.none_
		}
	}
}
