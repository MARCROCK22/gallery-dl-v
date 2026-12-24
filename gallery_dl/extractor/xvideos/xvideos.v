// Copyright 2017-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.xvideos.com/
module xvideos

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?xvideos\.com/(?:profiles|(?:amateur-|model-)?channels)'

// site is what the classes have in common.
const site = Class{
	category: 'xvideos'
	root:     'https://www.xvideos.com'
}

pub const classes = [
	Class{
		...site
		name:          'XvideosGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{user[name]}', '{gallery[id]} {gallery[title]}']
		filename_fmt:  '{category}_{gallery[id]}_{num:>03}.{extension}'
		archive_fmt:   '{gallery[id]}_{num}'
		pattern:       base_pattern + r'/([^/?#]+)/photos/(\d+)'
		example:       'https://www.xvideos.com/profiles/USER/photos/12345'
		new:           fn () Site {
			return &XvideosGallery{}
		}
	},
	Class{
		...site
		name:             'XvideosUserExtractor'
		subcategory:      'user'
		categorytransfer: true
		pattern:          base_pattern + '/([^/?#]+)/?(?:#.*)?\$'
		example:          'https://www.xvideos.com/profiles/USER'
		new:              fn () Site {
			return &XvideosUser{}
		}
	},
]

// XvideosGallery is for user profile galleries on xvideos.com.
struct XvideosGallery {
	extractor.GalleryExtractor
mut:
	user       string
	gallery_id string
}

fn (mut x XvideosGallery) setup() ! {
	x.user, x.gallery_id = x.group(0), x.group(1)
	x.page_url = '${x.root}/profiles/${x.user}/photos/${x.gallery_id}'
}

fn (mut x XvideosGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x XvideosGallery) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	user := value.dict({
		'id':      v(text.parse_int(extr.get('"id_user":', ',')))
		'display': v(extr.get('"display":"', '"'))
		'sex':     v(extr.get('"sex":"', '"'))
		'name':    v(x.user)
	})
	title := extr.get('"title":"', '"')
	user.set('description', text.strip(extr.get('<small class="mobile-hide">', '</small>')))
	tags := text.strip(extr.get('<em>Tagged:</em>', '<'))

	return value.dict({
		'user':    user
		'gallery': value.dict({
			'id':    v(text.parse_int(x.gallery_id))
			'title': v(text.unescape(title))
			'tags':  v(if tags != '' { text.unescape(tags).split(', ') } else { []string{} })
		})
	})
}

fn (mut x XvideosGallery) images(first string, emit Emit) ! {
	mut page := first
	mut results := text.extract_iter(page, '<a class="embed-responsive-item" href="', '"')

	if results.len == 0 {
		// upstream returns None, which GalleryExtractor.items() cannot iterate over
		return value.new_error('TypeError', "'NoneType' object is not iterable")
	}

	for results.len % 500 == 0 {
		path := text.rextr(page, ' href="', '"', pos: page.index('>Next</') or { -1 })
		if path == '' {
			break
		}
		page = x.request(x.root + path)!.text()
		results << text.extract_iter(page, '<a class="embed-responsive-item" href="', '"')
	}

	for url in results {
		emit(extractor.image(url))!
	}
}

// XvideosUser is for user profiles on xvideos.com.
struct XvideosUser {
	extractor.Extractor
mut:
	user string
}

fn (mut x XvideosUser) setup() ! {
	x.user = x.group(0)
}

fn (mut x XvideosUser) items() ! {
	page := x.request('${x.root}/profiles/${x.user}', notfound: x.subcategory)!.text()
	data := util.json_loads(text.extr(page, 'xv.conf=', ';</script>'))!.at('data')!

	entries := data.at('galleries')!
	if !entries.is_dict() {
		return
	}
	entries.delete('0')

	mut galleries := []Value{}
	for gid, gdata in entries.items() {
		galleries << value.dict({
			'id':         v(text.parse_int(gid))
			'title':      v(text.unescape(gdata.at('title')!.str()))
			'count':      gdata.at('nb_pics')!
			'_extractor': v('XvideosGalleryExtractor')
		})
	}
	galleries.sort(a.get('id').int() < b.get('id').int())

	base := '${x.root}/profiles/${x.user}/photos/'
	for gallery in galleries {
		x.yield_queue(base + gallery.get('id').str(), gallery)!
	}
}
