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

fn accept_nsfw(mut x extractor.Extractor) {
	x.cookies.set('ld_nsfw_ok', '1', 'lensdump.com')
}

fn pagination(mut x extractor.Extractor, first string, begin string, end string, emit Emit) ! {
	mut page := first
	for {
		for item in text.extract_iter(page, begin, end) {
			emit(v(item))!
		}

		pos := page.index(' data-load-more ') or { break }
		next := text.rextr(page, 'data-src="', '"', pos: pos)
		if next == '' {
			break
		}

		page = x.request(x.root + text.unescape(next))!.text()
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

fn (mut x LensdumpAlbum) init() ! {
	mut base := x.base()
	accept_nsfw(mut base)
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
	pagination(mut base, page, '<a class="tile" ', '>', fn [emit] (item Value) ! {
		tile := item.str()
		mut object := text.extr(tile, "data-object='", "'")
		if object == '' {
			object = text.extr(tile, 'data-object="', '"')
		}
		data := util.json_loads(text.unquote(object))!
		image := data.at('image')!
		user := data.get('user')
		name := data.get('filename').as_str('rfind')!

		// without a dot in the name, that is all but its last character
		image_id := if dot := name.last_index('.') { name[..dot] } else { value.slice(name, 0, -1) }
		image_url := image.get('url')
		mut image_title := data.get('title')
		if !image_title.is_none() {
			image_title = v(text.unescape(image_title.str()))
		}

		emit(extractor.image(image_url.str(), value.dict({
			'id':        v(image_id)
			'url':       image_url
			'title':     image_title
			'name':      data.get('filename')
			'filename':  v(image_id)
			'extension': data.get('extension')
			'width':     v(text.parse_int(data.get('width')))
			'height':    v(text.parse_int(data.get('height')))
			'size':      v(text.parse_int(image.get('size')))
			'user':      if user.truthy() { user.get('username') } else { v('') }
		})))!
	})!
}

struct Lensdump {
	extractor.Extractor
}

fn (mut x Lensdump) init() ! {
	mut base := x.base()
	accept_nsfw(mut base)
}

// LensdumpAlbums is for album lists from lensdump.com
struct LensdumpAlbums {
	Lensdump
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

	base_url := x.root + '/a/'
	data := v({
		'_extractor': 'LensdumpAlbumExtractor'
	})
	mut base := x.base()
	pagination(mut base, page, 'data-code="', '"', fn [mut x, base_url, data] (album_code Value) ! {
		x.yield_queue(base_url + album_code.str(), data)!
	})!
}

// LensdumpImage is for individual images on lensdump.com
struct LensdumpImage {
	Lensdump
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
	data.set('width', text.parse_int(extr.get('property="og:image:width" content="', '"')))
	data.set('height', text.parse_int(extr.get('property="og:image:height" content="', '"')))
	data.set('date', dt.parse_iso(extr.get('datetime="', '"')))

	text.nameext_from_url(url, data)
	x.yield_directory(data)!
	x.yield_url(url, data)!
}
