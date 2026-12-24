// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.dcinside.com/
module dcinside

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category: 'dcinside'
}

pub const classes = [
	Class{
		...site
		name:          'DcinsideGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{username}']
		filename_fmt:  '{id} {title} {num:>02}.{extension}'
		archive_fmt:   '{id}_{num}'
		root:          'https://gall.dcinside.com'
		pattern:       r'(?:https?://)?gall\.dcinside\.com(/(?:mgallery/)?board/view/?\?([^#]+))'
		example:       'https://gall.dcinside.com/board/view/?id=ID&no=12345'
		new:           fn () Site {
			return &DcinsideGallery{}
		}
	},
	Class{
		...site
		name:        'DcinsideUserExtractor'
		subcategory: 'user'
		root:        'https://gallog.dcinside.com'
		pattern:     r'(?:https?://)?gallog\.dcinside\.com/([^/?#]+)(?:(/posting(?:/index)?)/?\?([^#]+))?'
		example:     'https://gallog.dcinside.com/USER'
		new:         fn () Site {
			return &DcinsideUser{}
		}
	},
]

struct DcinsideGallery {
	extractor.GalleryExtractor
}

fn (mut x DcinsideGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x DcinsideGallery) metadata(page string) !Value {
	// potentially invalid JSON-LD due to unescaped " quotes
	// -> extract data manually
	mut extr := text.extract_from(page)
	params := text.parse_query(x.group(1))

	return value.dict({
		'id':            v(text.parse_int(params.get('no')))
		'board':         params.get('id')
		'title':         v(extr.get('"headline":"', '",\r'))
		'content':       v(extr.get('"articleBody":"', '",\r'))
		'date':          v(dt.parse_iso(extr.get('"datePublished":"', '"')))
		'display_name':  v(extr.get('"name":"', '",\r'))
		'username':      v(extr.get('"url":"https://gallog.dcinside.com/', '"'))
		'comments':      v(text.parse_int(extr.get('"userInteractionCount": ', ' ')))
		'views':         v(text.parse_int(extr.get('"userInteractionCount": ', ' ')))
		'_http_headers': value.dict({
			'Accept-Encoding': v('identity')
		})
	})
}

fn (mut x DcinsideGallery) images(page string, emit Emit) ! {
	base := 'https://image.dcinside.com/viewimage.php?no='
	abox := text.extr(page, 'class="appending_file_box', '</div>')

	write_div := text.extr(page, 'class="write_div', '</div>')
	if write_div != '' {
		for img in text.extract_iter(write_div, '<img', '>') {
			data := value.dict({
				'fid':       v(text.extr(img, '?id=', '&'))
				'alt':       v(text.extr(img, ' alt="', '"'))
				'extension': v('jpg')
			})
			mut url := text.extr(img, ' data-original="', '"')
			if url == '' {
				url = text.extr(img, ' src="', '"')
			}
			if url == '' {
				url = text.extr(img, " src='", "'")
			}
			url = text.unescape(url)
			key := text.extr(img, '/viewimagePop.php?no=', "'")
			if key != '' {
				data.set('_fallback', [url])
				data.set('no', key)
				url = base + key
				name := text.extr(abox, key + '&f_no=', '"')
				if name != '' {
					text.nameext_from_name(text.unquote(text.unescape(name)), data)
				}
			}
			emit(extractor.image(url, data))!
		}
		return
	}

	image := text.extr(page, '"image":{', '}')
	if image != '' {
		url := text.extr(image, '"URL":"', '"')
		emit(extractor.image(url, value.dict({
			'extension': v('jpg')
		})))!
		return
	}

	// upstream returns None
	return value.new_error('TypeError', "'NoneType' object is not iterable")
}

struct DcinsideUser {
	extractor.Extractor
}

fn (mut x DcinsideUser) items() ! {
	path := if x.has_group(1) { x.group(1) } else { '/posting' }
	url := '${x.root}/${x.group(0)}${path}'
	params := text.parse_query(x.group(2))
	params.set('p', text.parse_int(params.get('p'), 1))

	data := value.dict({
		'_extractor': v('DcinsideGalleryExtractor')
	})
	for {
		page := x.request(url, params: params)!.text()

		for href in text.extract_iter(page, '<a class="link " href="', '"') {
			x.yield_queue(text.unescape(href), data)!
		}

		if !page.contains('</em><a href=') {
			break
		}
		params.set('p', params.get('p').int() + 1)
	}
}
