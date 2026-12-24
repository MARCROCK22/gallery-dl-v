// Copyright 2015-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://dynasty-scans.com/
module dynastyscans

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, v }
import gallery_dl.xml

const base_pattern = r'(?:https?://)?(?:www\.)?dynasty-scans\.com'

// site is what the classes have in common.
const site = Class{
	category:      'dynastyscans'
	directory_fmt: ['{category}', 'Images']
	filename_fmt:  '{image_id}.{extension}'
	archive_fmt:   'i_{image_id}'
	root:          'https://dynasty-scans.com'
}

pub const classes = [
	Class{
		...extractor.chapter_class
		name:     'DynastyscansChapterExtractor'
		category: 'dynastyscans'
		root:     'https://dynasty-scans.com'
		pattern:  base_pattern + '(/chapters/[^/?#]+)'
		example:  'https://dynasty-scans.com/chapters/NAME'
		new:      fn () Site {
			return &DynastyscansChapter{}
		}
	},
	Class{
		...extractor.manga_class
		name:         'DynastyscansMangaExtractor'
		category:     'dynastyscans'
		root:         'https://dynasty-scans.com'
		chapterclass: 'DynastyscansChapterExtractor'
		reverse:      false
		pattern:      base_pattern + '(/series/[^/?#]+)'
		example:      'https://dynasty-scans.com/series/NAME'
		new:          fn () Site {
			return &DynastyscansManga{}
		}
	},
	Class{
		...site
		name:        'DynastyscansSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/images/?(?:\?([^#]+))?$'
		example:     'https://dynasty-scans.com/images?QUERY'
		new:         fn () Site {
			return &DynastyscansSearch{}
		}
	},
	Class{
		...site
		name:        'DynastyscansImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/images/(\d+)'
		example:     'https://dynasty-scans.com/images/12345'
		new:         fn () Site {
			return &DynastyscansImage{}
		}
	},
	Class{
		...site
		name:        'DynastyscansAnthologyExtractor'
		subcategory: 'anthology'
		pattern:     base_pattern + '/anthologies/([^/?#]+)'
		example:     'https://dynasty-scans.com/anthologies/TITLE'
		new:         fn () Site {
			return &DynastyscansAnthology{}
		}
	},
]

struct DynastyscansChapter {
	extractor.GalleryExtractor
}

fn (mut x DynastyscansChapter) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x DynastyscansChapter) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	m := re.re(r'(?:<a[^>]*>)?([^<]+)(?:</a>)?' + // manga name
	r'(?: ch(\d+)([^:<]*))?' + // chapter info
	r'(?:: (.+))?' // title
	).match_(extr.get("<h3 id='chapter-title'><b>", '</b>')) or {
		return value.new_error('TypeError', "'NoneType' object is not subscriptable")
	}
	author := extr.get(' by ', '</a>')
	group := extr.get('"icon-print"></i> ', '</span>')
	mut group_name := text.remove_html(group)
	if group_name == '' {
		group_name = text.extr(group, ' alt="', '"')
	}

	data := new_dict()
	data.set('manga', text.unescape(m.group(1)))
	data.set('chapter', text.parse_int(m.group(2)))
	data.set('chapter_minor', m.group(3))
	data.set('title', text.unescape(m.group(4)))
	data.set('author', text.remove_html(author))
	data.set('group', group_name)
	data.set('date', dt.parse(extr.get('"icon-calendar"></i> ', '<'), '%b %d, %Y'))
	data.set('tags', text.split_html(extr.get("class='tags'>", "<div id='chapter-actions'")))
	data.set('lang', 'en')
	data.set('language', 'English')
	return data
}

fn (mut x DynastyscansChapter) images(page string, emit Emit) ! {
	data := text.extr(page, 'var pages = ', ';\n')
	for img in util.json_loads(data)!.iter()! {
		emit(extractor.image(x.root + img.at('image')!.to_str()!))!
	}
}

struct DynastyscansManga {
	extractor.MangaExtractor
}

fn (mut x DynastyscansManga) items() ! {
	extractor.manga_items(mut x)!
}

fn (mut x DynastyscansManga) chapters(page string) ![]Value {
	return text.extract_iter(page, '<dd>\n<a href="', '"').map(extractor.chapter(x.root + it,
		new_dict()))
}

struct DynastyscansSearch {
	extractor.Extractor
mut:
	query string
}

fn (mut x DynastyscansSearch) setup() ! {
	x.query = x.group(0)
}

fn (mut x DynastyscansSearch) items() ! {
	x.yield_directory(new_dict())!
	x.images(fn [mut x] (image_id Value) ! {
		x.image(image_id.str())!
	})!
}

fn (mut x DynastyscansSearch) image(image_id string) ! {
	image := x.parse_image_page(image_id)!
	url := image.at('url')!.str()
	x.yield_url(url, text.nameext_from_url(url, image))!
}

fn (mut x DynastyscansSearch) parse_image_page(image_id string) !Value {
	mut extr := text.extract_from(x.request('${x.root}/images/${image_id}')!.text())

	date := extr.get("class='create_at'>", '</span>')
	tags := extr.get("class='tags'>", '</span>')
	mut src := extr.get("class='btn-group'>", '</div>')
	url := extr.get(' src="', '"')

	src = if src.contains('Source<') { text.extr(src, 'href="', '"') } else { '' }

	return value.dict({
		'url':      v(x.root + url)
		'image_id': v(text.parse_int(image_id))
		'tags':     v(text.split_html(tags))
		'date':     v(text.remove_html(date))
		'source':   v(text.unescape(src))
	})
}

fn (mut x DynastyscansSearch) images(emit Emit) ! {
	url := x.root + '/images?' + x.query.replace('[]', '%5B%5D')
	mut num := 1
	params := value.dict({
		'page': v(num)
	})

	for {
		page := x.request(url, params: params)!.text()
		for image_id in text.extract_iter(page, '"/images/', '"') {
			emit(v(image_id))!
		}
		if !page.contains('rel="next"') {
			return
		}
		num++
		params.set('page', num)
	}
}

struct DynastyscansImage {
	DynastyscansSearch
}

fn (mut x DynastyscansImage) items() ! {
	x.yield_directory(new_dict())!
	x.image(x.query)!
}

struct DynastyscansAnthology {
	DynastyscansSearch
}

fn (mut x DynastyscansAnthology) items() ! {
	url := '${x.root}/anthologies/${x.group(0)}'
	root := x.request_xml(url + '.atom', xmlns: false)!

	data := value.dict({
		'_extractor': v('DynastyscansChapterExtractor')
		'anthology':  v(value.slice(text_of(root.idx(3)!)!, 28))
	})

	if x.config('metadata', v(false)).truthy() {
		page := x.request(url)!.text()
		alert := text.extr(page, "<div class='alert", '</div>')

		data.set('alert', if alert != '' {
			v(text.split_html(alert)#[1..])
		} else {
			value.tuple([])
		})
		data.set('status', text.extr(page, '<small>&mdash; ', '</small>'))
		data.set('description', text.extr(page, "<div class='description'>", '</div>'))
	}

	for element in root.children {
		if element.tag != 'entry' {
			continue
		}
		content := element.idx(6)!.idx(0)!
		data.set('author', value.slice(text_of(content.idx(0)!)!, 8))
		data.set('scanlator', value.slice(text_of(content.idx(1)!)!, 11))
		data.set('tags', text.lower(value.slice(text_of(content.idx(2)!)!, 6)).split(', '))
		data.set('title', if title := element.idx(5)!.text { v(title) } else { value.none_ })
		data.set('date', dt.parse_iso(element.idx(1)!.text or { '' }))
		data.set('date_updated', dt.parse_iso(element.idx(2)!.text or { '' }))
		x.yield_queue(element.idx(4)!.text or { '' }, data)!
	}
}

// text_of is the text of an element, to slice it.
fn text_of(element &xml.Element) !string {
	return element.text or {
		return value.new_error('TypeError', "'NoneType' object is not subscriptable")
	}
}
