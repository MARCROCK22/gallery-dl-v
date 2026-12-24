// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://listal.com
module listal

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?listal\.com'

// site is what the classes have in common.
const site = Class{
	category:      'listal'
	directory_fmt: ['{category}', '{title}']
	filename_fmt:  '{id}_{filename}.{extension}'
	archive_fmt:   '{id}/{filename}'
	root:          'https://www.listal.com'
}

pub const classes = [
	Class{
		...site
		name:        'ListalImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/viewimage/(\d+)'
		example:     'https://www.listal.com/viewimage/12345678'
		new:         fn () Site {
			return &ListalImage{}
		}
	},
	Class{
		...site
		name:        'ListalPeopleExtractor'
		subcategory: 'people'
		pattern:     base_pattern + '/([^/?#]+)/pictures'
		example:     'https://www.listal.com/NAME/pictures'
		new:         fn () Site {
			return &ListalPeople{}
		}
	},
]

// Listal is the base of the Listal extractors.
struct Listal {
	extractor.Extractor
}

// ListalSite is a site whose items() is image_items().
interface ListalSite {
	Site
mut:
	image_ids(emit Emit) !
	extract_image(image_id string) !Value
}

// image_items is upstream's ListalExtractor.items().
fn image_items(mut s ListalSite) ! {
	mut x := s.base()
	s.image_ids(fn [mut s, mut x] (image_id Value) ! {
		img := s.extract_image(image_id.str())!
		url := img.at('url')!.str()
		text.nameext_from_url(url, img)
		x.yield_directory(img)!
		x.yield_url(url, img)!
	})!
}

// pagination emits the pages: from number `first` on, or else from that of `base_url` itself.
fn (mut x Listal) pagination(base_url string, emit Emit, first ...int) ! {
	mut pnum := first[0] or { 1 }
	mut url := if first.len == 0 { base_url } else { '${base_url}/${pnum}' }

	for {
		page := x.request(url)!.text()

		emit(v(page))!

		if page.contains("<span class='nextprev'>Next") {
			return
		}
		pnum++
		url = '${base_url}/${pnum}'
	}
}

fn (mut x Listal) extract_image(image_id string) !Value {
	page := x.request('${x.root}/viewimage/${image_id}h')!.text()
	mut extr := text.extract_from(page)

	img := new_dict()
	img.set('id', image_id)
	img.set('url', extr.get("<div><center><img src='", "'"))
	img.set('title', text.unescape(extr.get('title="', '"')))
	img.set('width', text.parse_int(extr.get("width='", "'")))
	img.set('height', text.parse_int(extr.get("height='", "'")))
	img.set('author_url', extr.get("Added by <a href='", "'"))
	img.set('author', text.unescape(extr.get('>', '<')))
	img.set('date', dt.parse(extr.get(' ago on ', '<'), '%d %B %Y %H:%M'))
	return img
}

// ListalImage is for listal pictures
struct ListalImage {
	Listal
}

fn (mut x ListalImage) items() ! {
	image_items(mut x)!
}

fn (mut x ListalImage) image_ids(emit Emit) ! {
	emit(v(x.group(0)))!
}

// ListalPeople is for listal people pictures
struct ListalPeople {
	Listal
}

fn (mut x ListalPeople) items() ! {
	image_items(mut x)!
}

fn (mut x ListalPeople) image_ids(emit Emit) ! {
	url := '${x.root}/${x.group(0)}/pictures'
	x.pagination(url, fn [emit] (page Value) ! {
		for image_id in text.extract_iter(page.str(), 'listal.com/viewimage/', "'") {
			emit(v(image_id))!
		}
	})!
}
