// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractor for https://telegra.ph/
module telegraph

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:          'TelegraphGalleryExtractor'
		category:      'telegraph'
		directory_fmt: ['{category}', '{slug}']
		filename_fmt:  '{num_formatted}_{filename}.{extension}'
		archive_fmt:   '{slug}_{num}'
		root:          'https://telegra.ph'
		pattern:       r'(?:https?://)(?:www\.)??telegra\.ph(/[^/?#]+)'
		example:       'https://telegra.ph/TITLE'
		new:           fn () Site {
			return &TelegraphGallery{}
		}
	},
]

struct TelegraphGallery {
	extractor.GalleryExtractor
mut:
	html string
}

fn (mut x TelegraphGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x TelegraphGallery) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	data := value.dict({
		'title':       v(text.unescape(extr.get('property="og:title" content="', '"')))
		'description': v(text.unescape(extr.get('property="og:description" content="', '"')))
		'date':        v(dt.parse_iso(extr.get('property="article:published_time" content="', '"')))
		'author':      v(text.unescape(extr.get('property="article:author" content="', '"')))
		'post_url':    v(text.unescape(extr.get('rel="canonical" href="', '"')))
	})

	// without an article, this is what comes after the first '>', but for the last character
	pos := if i := page.index('<article') { i + 8 } else { value.slice(page, 0, 7).len }
	start := (text.index(page, '>', pos) or { -1 }) + 1
	x.html = if end := text.index(page, '</article>', pos) {
		if start < end { page[start..end] } else { '' }
	} else {
		value.slice(page[start..], 0, -1)
	}
	data.set('html', x.html)
	data.set('links', text.extract_urls(x.html))
	data.set('slug', value.slice(data.get('post_url').str(), 19))

	return data
}

fn (mut x TelegraphGallery) images(page string, emit Emit) ! {
	mut figures := text.extract_iter(x.html, '<figure>', '</figure>')
	if figures.len == 0 {
		figures = text.extract_iter(x.html, '<img', '>')
	}
	num_zeroes := figures.len.str().len
	mut num := 0

	for figure in figures {
		mut url, pos := text.extract(figure, 'src="', '"')
		if pos == 0 {
			return value.new_error('AttributeError', "'NoneType' object has no attribute 'startswith'")
		}
		if url.starts_with('/embed/') {
			continue
		} else if url == '' {
			return value.new_error('IndexError', 'string index out of range')
		} else if url[0] == `/` {
			url = x.root + url
		}
		caption, _ := text.extract(figure, '<figcaption>', '<', pos)
		num++

		number := num.str()
		emit(extractor.image(url, value.dict({
			'url':           v(url)
			'caption':       v(text.unescape(caption))
			'num':           v(num)
			'num_formatted': v('0'.repeat(num_zeroes - number.len) + number)
		})))!
	}
}
