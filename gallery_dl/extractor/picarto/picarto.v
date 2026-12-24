// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://picarto.tv/
module picarto

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'PicartoGalleryExtractor'
		category:      'picarto'
		directory_fmt: ['{category}', '{channel[name]}']
		filename_fmt:  '{id} {title}.{extension}'
		archive_fmt:   '{id}'
		root:          'https://picarto.tv'
		pattern:       r'(?:https?://)?picarto\.tv/([^/?#]+)/gallery'
		example:       'https://picarto.tv/USER/gallery/TITLE/'
		new:           fn () Site {
			return &Gallery{}
		}
	},
]

// Gallery is for picarto galleries
struct Gallery {
	extractor.Extractor
mut:
	username string
}

fn (mut x Gallery) setup() ! {
	x.username = x.group(0)
}

fn (mut x Gallery) items() ! {
	x.posts(fn [mut x] (post Value) ! {
		post.set('date', dt.parse_iso(post.at('created_at')!))
		variations := post.pop('variations')
		x.yield_directory(post)!

		if !post.at('default_image')!.truthy() {
			return
		}
		x.image(post)!

		for variation in variations.arr() {
			post.update(variation)
			x.image(post)!
		}
	})!
}

fn (mut x Gallery) image(post Value) ! {
	url := 'https://images.picarto.tv/gallery/' + post.at('default_image', 'name')!.to_str()!
	text.nameext_from_url(url, post)
	x.yield_url(url, post)!
}

fn (mut x Gallery) posts(emit Emit) ! {
	url := 'https://ptvintern.picarto.tv/api/channel-gallery'
	mut page := 1

	for {
		posts := x.request_json(url,
			params: value.dict({
				'first':                       v('30')
				'page':                        v(page)
				'filter_params[album_id]':     v('')
				'filter_params[channel_name]': v(x.username)
				'filter_params[q]':            v('')
				'filter_params[visibility]':   v('')
				'order_by[field]':             v('published_at')
				'order_by[order]':             v('DESC')
			})
		)!
		if !posts.truthy() {
			return
		}
		for post in posts.iter()! {
			emit(post)!
		}
		page++
	}
}
