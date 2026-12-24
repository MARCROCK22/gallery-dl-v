// Copyright 2016-2017 Leonardo Taccari
// Copyright 2017-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.slideshare.net/
module slideshare

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		name:          'SlidesharePresentationExtractor'
		category:      'slideshare'
		subcategory:   'presentation'
		directory_fmt: ['{category}', '{user}']
		filename_fmt:  '{presentation}-{num:>02}.{extension}'
		archive_fmt:   '{presentation}_{num}'
		pattern:       r'(?:https?://)?(?:www\.)?slideshare\.net/(?:mobile/)?([^/?#]+)/([^/?#]+)'
		example:       'https://www.slideshare.net/USER/PRESENTATION'
		new:           fn () Site {
			return &SlidesharePresentation{}
		}
	},
]

// SlidesharePresentation is for images from a presentation on slideshare.net.
struct SlidesharePresentation {
	extractor.GalleryExtractor
mut:
	user         string
	presentation string
	slideshow    Value
}

fn (mut x SlidesharePresentation) setup() ! {
	x.user, x.presentation = x.group(0), x.group(1)
	x.page_url = 'https://www.slideshare.net/${x.user}/${x.presentation}'
}

fn (mut x SlidesharePresentation) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x SlidesharePresentation) metadata(page string) !Value {
	data := x.extract_nextdata(page)!
	slideshow := data.at('props', 'pageProps', 'slideshow')!
	x.slideshow = slideshow

	return value.dict({
		'user':         slideshow.at('username')!
		'presentation': v(x.presentation)
		'title':        v(text.strip(slideshow.at('title')!.as_str('strip')!))
		'description':  v(text.strip(slideshow.at('description')!.as_str('strip')!))
		'views':        slideshow.at('views')!
		'likes':        slideshow.at('likes')!
		'date':         v(dt.parse_iso(value.slice(slideshow.at('createdAt')!.to_str()!, 0, 19)))
	})
}

fn (mut x SlidesharePresentation) images(page string, emit Emit) ! {
	slides := x.slideshow.at('slides')!
	begin := '${slides.at('host')!}/${slides.at('imageLocation')!}/95/${slides.at('title')!}-'
	end := '-1024.jpg'

	for n in 1 .. x.slideshow.at('totalSlides')!.int() + 1 {
		emit(extractor.image('${begin}${n}${end}'))!
	}
}
