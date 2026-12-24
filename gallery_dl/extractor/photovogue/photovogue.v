// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.vogue.com/photovogue/
module photovogue

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		name:          'PhotovogueUserExtractor'
		category:      'photovogue'
		subcategory:   'user'
		directory_fmt: ['{category}', '{photographer[id]} {photographer[name]}']
		filename_fmt:  '{id} {title}.{extension}'
		archive_fmt:   '{id}'
		pattern:       r'(?:https?://)?(?:www\.)?vogue\.com/photovogue/photographers/(\d+)'
		example:       'https://www.vogue.com/photovogue/photographers/12345'
		new:           fn () Site {
			return &User{}
		}
	},
]

struct User {
	extractor.Extractor
mut:
	user_id string
}

fn (mut x User) setup() ! {
	x.user_id = x.group(0)
}

fn (mut x User) items() ! {
	x.photos(fn [mut x] (photo Value) ! {
		url := photo.at('gallery_image')!.str()
		photo.set('title', text.strip(photo.at('title')!.as_str('strip')!))
		photo.set('date', dt.parse_iso(photo.at('date')!))

		x.yield_directory(photo)!
		x.yield_url(url, text.nameext_from_url(url, photo))!
	})!
}

fn (mut x User) photos(emit Emit) ! {
	url := 'https://api.vogue.com/production/photos'
	mut page := 0

	for {
		data := x.request_json(url,
			params: value.dict({
				'count':           v('50')
				'order_by':        v('DESC')
				'page':            v(page)
				'photographer_id': v(x.user_id)
			})
		)!
		for photo in data.at('items')!.iter()! {
			emit(photo)!
		}

		if !data.at('has_next')!.truthy() {
			break
		}
		page++
	}
}
