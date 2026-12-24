// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.wikifeet.com/
module wikifeet

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'WikifeetGalleryExtractor'
		category:      'wikifeet'
		directory_fmt: ['{category}', '{celebrity}']
		filename_fmt:  '{category}_{celeb}_{pid}.{extension}'
		archive_fmt:   '{type}_{celeb}_{pid}'
		pattern:       r'(?:https?://)(?:(?:www\.)?wikifeetx?|men\.wikifeet)\.com/([^/?#]+)'
		example:       'https://www.wikifeet.com/CELEB'
		new:           fn () Site {
			return &WikifeetGallery{}
		}
	},
]

struct WikifeetGallery {
	extractor.GalleryExtractor
mut:
	type_ string
	celeb string
}

fn (mut x WikifeetGallery) setup() ! {
	x.root = text.root_from_url(x.url)
	if x.root.contains('wikifeetx.com') {
		x.set_category('wikifeetx', x.cls.subcategory)
	}
	x.type_ = if x.root.contains('://men.') { 'men' } else { 'women' }
	x.celeb = x.group(0)
	x.page_url = x.root + '/' + x.celeb
}

fn (mut x WikifeetGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x WikifeetGallery) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	return value.dict({
		'celeb':      v(x.celeb)
		'type':       v(x.type_)
		'birthplace': v(text.unescape(extr.get('"bplace":"', '"')))
		'birthday':   v(dt.parse_iso(value.slice(text.unescape(extr.get('"bdate":"', '"')), 0, 10)))
		'shoesize':   v(text.unescape(extr.get('"ssize":', ',')))
		'rating':     v(text.parse_float(extr.get('"score":', ',')))
		'celebrity':  v(text.unescape(extr.get('"cname":"', '"')))
	})
}

const tagmap = {
	'C': 'Close-up'
	'T': 'Toenails'
	'N': 'Nylons'
	'A': 'Arches'
	'S': 'Soles'
	'B': 'Barefoot'
}

fn (mut x WikifeetGallery) images(page string, emit Emit) ! {
	gallery := text.extr(page, '"gallery":[', '],')
	base := 'https://pics.wikifeet.com/${x.celeb}-Feet-'

	for data in util.json_loads('[${gallery}]')!.iter()! {
		mut tags := []string{}
		for tag in data.at('tags')!.iter()! {
			if name := tagmap[tag.str()] {
				tags << name
			}
		}
		emit(extractor.image('${base}${data.at('pid')!}.jpg', value.dict({
			'pid':    data.at('pid')!
			'width':  data.at('pw')!
			'height': data.at('ph')!
			'tags':   v(tags)
		})))!
	}
}
