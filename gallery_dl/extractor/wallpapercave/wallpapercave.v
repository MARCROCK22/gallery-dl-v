// Copyright 2021 David Hoppenbrouwers
// Copyright 2023-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://wallpapercave.com/
module wallpapercave

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value

pub const classes = [
	Class{
		name:        'WallpapercaveImageExtractor'
		category:    'wallpapercave'
		subcategory: 'image'
		root:        'https://wallpapercave.com'
		pattern:     r'(?:https?://)?(?:www\.)?wallpapercave\.com/'
		example:     'https://wallpapercave.com/w/wp12345'
		new:         fn () Site {
			return &WallpapercaveImage{}
		}
	},
]

struct WallpapercaveImage {
	extractor.Extractor
}

fn (mut x WallpapercaveImage) items() ! {
	page := x.request(text.ensure_http_scheme(x.url))!.text()

	paths := text.extract_iter(page, 'class="download" href="', '"')
	for path in paths {
		x.yield_image(path)!
	}
	if paths.len > 0 {
		return
	}

	if pos := page.index('id="tdownload"') {
		path, start := text.rextract(page, 'href="', '"', pos)
		if start == pos {
			// upstream has None as path
			x.yield_directory(text.nameext_from_url(''))!
			return value.new_error('TypeError', 'can only concatenate str (not "NoneType") to str')
		}
		x.yield_image(path)!
		return
	}

	for wp in text.extract_iter(page, 'class="wallpaper" id="wp', '</picture>') {
		path := text.rextr(wp, ' src="', '"')
		if path != '' {
			x.yield_image(path)!
		}
	}
}

fn (mut x WallpapercaveImage) yield_image(path string) ! {
	image := text.nameext_from_url(path)
	x.yield_directory(image)!
	x.yield_url(x.root + path, image)!
}
