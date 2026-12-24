// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://nudostar.tv/
module nudostar

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:[a-z]{2}.)?nudostar\.tv'

// site is what the classes have in common.
const site = Class{
	category:      'nudostar'
	directory_fmt: ['{category}', '{gallery_id} {title}']
	filename_fmt:  '{category}_{gallery_id}_{num:>03}.{extension}'
	archive_fmt:   '{gallery_id}_{num}'
	root:          'https://nudostar.tv'
}

pub const classes = [
	Class{
		...site
		name:        'NudostarModelExtractor'
		subcategory: 'model'
		pattern:     base_pattern + '(/models/([^/?#]+)/?)\$'
		example:     'https://nudostar.tv/models/MODEL/'
		new:         fn () Site {
			return &Model{}
		}
	},
	Class{
		...site
		name:        'NudostarImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'(/models/([^/?#]+)/(\d+)/)'
		example:     'https://nudostar.tv/models/MODEL/123/'
		new:         fn () Site {
			return &Image{}
		}
	},
]

// Nudostar is the base of the NudoStar extractors.
struct Nudostar {
	extractor.GalleryExtractor
}

fn (mut x Nudostar) metadata(page string) !Value {
	title, _, _ := text.rpartition(text.extr(page, '<title>', '<'), ' Nude ')
	names := title.split(' / ')
	slug := x.group(1)

	return value.dict({
		'gallery_id':  v(slug)
		'model_slug':  v(slug)
		'model_names': v(names)
		'model':       v(names[0])
		'title':       v('')
	})
}

// Model is for NudoStar models
struct Model {
	Nudostar
}

fn (mut x Model) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Model) images(page string, emit Emit) ! {
	lhs, _, rhs := rsplit(text.extr(page, '" src="https://nudostar.tv', '"'), '/')!
	name, cnt, end := rsplit(rhs, '_')!

	base := '${x.root}${lhs}/'
	path := '000/${name}_'
	_, _, extension := text.rpartition(end, '.')
	ext := '.' + extension

	for i in 1 .. int(v(cnt).to_int()!.int()) + 1 {
		emit(extractor.image('${base}${i / 1000 + 1}${path}${i:04}${ext}'))!
	}
}

// rsplit is `a, b, c = s.rsplit(sep, 2)`.
fn rsplit(s string, sep string) !(string, string, string) {
	parts := text.rsplit(s, sep, 2)
	if parts.len < 3 {
		return value.new_error('ValueError', 'not enough values to unpack (expected 3, got ${parts.len})')
	}
	return parts[0], parts[1], parts[2]
}

// Image is for NudoStar images
struct Image {
	Nudostar
}

fn (mut x Image) items() ! {
	page := x.request(x.page_url, notfound: x.subcategory)!.text()

	pos := page.index('class="headline"') or {
		return value.new_error('ValueError', 'substring not found')
	}
	img_url := text.extract_value(page[pos..], 'src="', '"')
	url := if img_url.is_none() { '' } else { img_url.str() }

	data := text.nameext_from_url(url, x.metadata(page)!)
	data.set('num', text.parse_int(x.group(2)))
	data.set('url', img_url)

	x.yield_directory(data)!
	x.yield_url(url, data)!
}
