// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://lensdump.com/
module lensdump

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?lensdump\.com'

// site is what the classes have in common.
const site = Class{
	category: 'lensdump'
	root:     'https://lensdump.com'
}

pub const classes = [
	Class{
		...extractor.gallery_class
		name:        'LensdumpAlbumExtractor'
		category:    'lensdump'
		subcategory: 'album'
		root:        'https://lensdump.com'
		pattern:     base_pattern + r'/a/(\w+)(?:/?\?([^#]+))?'
		example:     'https://lensdump.com/a/ID'
		new:         fn () Site {
			return &LensdumpAlbum{}
		}
	},
	Class{
		...site
		name:        'LensdumpAlbumsExtractor'
		subcategory: 'albums'
		pattern:     base_pattern + r'/(?![ai]/)([^/?#]+)(?:/?\?([^#]+))?'
		example:     'https://lensdump.com/USER'
		new:         fn () Site {
			return &LensdumpAlbums{}
		}
	},
	Class{
		...site
		name:         'LensdumpImageExtractor'
		subcategory:  'image'
		filename_fmt: '{category}_{id}{title:?_//}.{extension}'
		archive_fmt:  '{id}'
		pattern:      r'(?:https?://)?(?:(?:i\d?\.)?lensdump\.com|\w\.l3n\.co)/(?:i/)?(\w+)'
		example:      'https://lensdump.com/i/ID'
		new:          fn () Site {
			return &LensdumpImage{}
		}
	},
]

fn pagination(mut x extractor.Extractor, first string, begin string, end string, emit Emit) ! {
	mut page := first
	for {
		for item in text.extract_iter(page, begin, end) {
			emit(v(item))!
		}

		next := text.extr(page, ' data-pagination="next"', '>')
		if next == '' {
			return
		}

		url := text.urljoin(x.root, text.extr(next, 'href="', '"'))
		page = x.request(url)!.text()
	}
}

struct LensdumpAlbum {
	extractor.GalleryExtractor
mut:
	gallery_id string
}

fn (mut x LensdumpAlbum) setup() ! {
	x.images_lazy = true
	x.gallery_id = x.group(0)
	query := x.group(1)
	x.page_url = if query != '' {
		'${x.root}/a/${x.gallery_id}/?${query}'
	} else {
		'${x.root}/a/${x.gallery_id}'
	}
}

fn (mut x LensdumpAlbum) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x LensdumpAlbum) metadata(page string) !Value {
	title := text.extr(page, 'property="og:title" content="', '"')
	return v({
		'gallery_id': x.gallery_id
		'title':      text.unescape(text.strip(title))
	})
}

fn (mut x LensdumpAlbum) images(page string, emit Emit) ! {
	mut base := x.base()
	pagination(mut base, page, ' class="list-item ', '>', fn [emit] (item Value) ! {
		image := item.str()
		mut object := text.extr(image, "data-object='", "'")
		if object == '' {
			object = text.extr(image, 'data-object="', '"')
		}
		data := util.json_loads(text.unquote(object))!
		image_id := data.get('name')
		image_url := data.get('url')
		mut image_title := data.get('title')
		if !image_title.is_none() {
			image_title = v(text.unescape(image_title.str()))
		}

		emit(extractor.image(image_url.str(), value.dict({
			'id':        image_id
			'url':       image_url
			'title':     image_title
			'name':      data.get('filename')
			'filename':  image_id
			'extension': data.get('extension')
			'width':     v(text.parse_int(data.get('width')))
			'height':    v(text.parse_int(data.get('height')))
		})))!
	})!
}

// LensdumpAlbums is for album lists from lensdump.com
struct LensdumpAlbums {
	extractor.Extractor
}

fn (mut x LensdumpAlbums) items() ! {
	user, query := x.group(0), x.group(1)
	url := '${x.root}/${user}/'
	params := if query != '' {
		text.parse_query(query)
	} else {
		v({
			'sort': 'date_asc'
			'page': '1'
		})
	}
	page := x.request(url, params: params)!.text()

	data := v({
		'_extractor': 'LensdumpAlbumExtractor'
	})
	mut base := x.base()
	pagination(mut base, page, 'data-url-short="', '"', fn [mut x, data] (album_path Value) ! {
		album_url := text.urljoin(x.root, album_path.str())
		x.yield_queue(album_url, data)!
	})!
}

// LensdumpImage is for individual images on lensdump.com
struct LensdumpImage {
	extractor.Extractor
}

fn (mut x LensdumpImage) items() ! {
	key := x.group(0)
	page := x.request('${x.root}/i/${key}')!.text()
	mut extr := text.extract_from(page)

	data := new_dict()
	data.set('id', key)
	data.set('title', text.unescape(extr.get('property="og:title" content="', '"')))
	url := extr.get('property="og:image" content="', '"')
	data.set('url', url)
	data.set('width', text.parse_int(extr.get('property="image:width" content="', '"')))
	data.set('height', text.parse_int(extr.get('property="image:height" content="', '"')))
	data.set('date', dt.parse_iso(extr.get('<span title="', '"')))

	text.nameext_from_url(url, data)
	x.yield_directory(data)!
	x.yield_url(url, data)!
}
