// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://motherless.xxx/
module motherless

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.value { DateTime, Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?motherless\.(?:xxx|com)'

// site is what the classes have in common.
const site = Class{
	category:     'motherless'
	filename_fmt: '{id} {title}.{extension}'
	root:         'https://motherless.xxx'
}

pub const classes = [
	Class{
		...site
		name:        'MotherlessMediaExtractor'
		subcategory: 'media'
		archive_fmt: '{id}'
		pattern:     base_pattern + '/((?:g/[^/?#]+/|G[IV]?[A-Z0-9]+/)?(?!G)[A-Z0-9]+)'
		example:     'https://motherless.xxx/ABC123'
		new:         fn () Site {
			return &MotherlessMedia{}
		}
	},
	Class{
		...site
		name:          'MotherlessGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{uploader}', '{gallery_id} {gallery_title}']
		archive_fmt:   '{gallery_id}_{id}'
		pattern:       base_pattern + '/G([IVG])?([A-Z0-9]+)/?\$'
		example:       'https://motherless.xxx/GABC123'
		new:           fn () Site {
			return &MotherlessGallery{}
		}
	},
	Class{
		...site
		name:          'MotherlessGroupExtractor'
		subcategory:   'group'
		directory_fmt: ['{category}', '{uploader}', '{group_id} {group_title}']
		archive_fmt:   '{group_id}_{id}'
		pattern:       base_pattern + '/g([iv]?)/?([a-z0-9_]+)/?\$'
		example:       'https://motherless.xxx/g/abc123'
		new:           fn () Site {
			return &MotherlessGroup{}
		}
	},
]

// Motherless is the base of the motherless extractors.
struct Motherless {
	extractor.Extractor
mut:
	num int
}

fn (mut x Motherless) init() ! {
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		return x.checked_request(url, a)!
	}
}

// checked_request is request() of upstream's class, until there is a response without an error.
fn (mut x Motherless) checked_request(url string, a RequestArgs) !&http.Response {
	response := x.base_request(url, a)!

	content := response.content()!.bytestr()
	if content.contains('<div class="error-page')
		|| content.contains(">The page you're looking for cannot be found.<") {
		return exception.not_found('page')
	}

	x.on_request = none
	return response
}

fn (mut x Motherless) extract_media(media_path string) !Value {
	page := x.request('${x.root}/${media_path}')!.text()
	mut extr := text.extract_from(page)

	path, _, media_id := text.rpartition(media_path, '/')
	data := new_dict()
	data.set('id', media_id)
	data.set('title', text.unescape(without_site(extr.get('<title>', '<'))))
	data.set('type', extr.get("__mediatype = '", "'"))
	data.set('group', extr.get("__group = '", "'"))
	data.set('url', extr.get("__fileurl = '", "'"))
	tags := extr.get('class="media-meta-tags">', '</div>')
	data.set('tags', text.extract_iter(tags, '>#', '<').map(text.unescape(it)))
	data.set('views', text.parse_int(extr.get('class="count">', ' ').replace(',', '')))
	data.set('favorites', text.parse_int(extr.get('class="count">', ' ').replace(',', '')))
	data.set('date', parse_datetime(extr.get('class="count">', '<'))!)
	data.set('uploader', text.unescape(text.strip(extr.get('class="username">', '<'))))

	if path.starts_with('G') {
		gallery_id := path[1..]
		data.set('gallery_id', gallery_id)
		data.set('gallery_title', x.gallery_title(gallery_id, page)!)
	} else if path.starts_with('g') {
		group_id := path#[2..]
		data.set('group_id', group_id)
		data.set('group_title', x.group_title(group_id, page)!)
	}

	return data
}

// without_site is a page's title without the ' | ' and the name of the site at its end.
fn without_site(title string) string {
	pos := title.last_index(' | ') or { return value.slice(title, 0, -1) }
	return title[..pos]
}

fn (mut x Motherless) pagination(first string, emit Emit) ! {
	mut page := first
	for {
		for thumb in text.extract_iter(page, 'class="thumb-container', '</div>') {
			emit(v(thumb))!
		}

		url := text.extr(page, '<link rel="next" href="', '"')
		if url == '' {
			return
		}
		page = x.request(text.unescape(url))!.text()
	}
}

fn (mut x Motherless) extract_data(page string, category string) !Value {
	mut extr := text.extract_from(page)

	gid := x.group(-1)
	title := if category == 'gallery' {
		x.gallery_title(gid, page)!
	} else {
		x.group_title(gid, page)!
	}
	creator := text.remove_html(extr.get('class="${category}-member-username">', '</'))
	count := extr.get('<span class="active">', ')').all_after_last('(').replace(',', '')

	return value.dict({
		'${category}_id':      v(gid)
		'${category}_title':   title
		'${category}_creator': v(creator)
		'uploader':            v(creator)
		'count':               v(text.parse_int(count))
	})
}

fn parse_thumb_data(thumb string) Value {
	mut extr := text.extract_from(thumb)

	data := new_dict()
	data.set('id', extr.get('data-codename="', '"'))
	typ := extr.get('data-mediatype="', '"')
	data.set('type', typ)
	thumbnail := extr.get('class="static" src="', '"')
	data.set('thumbnail', thumbnail)
	data.set('title', extr.get(' alt="', '"'))
	data.set('url', thumbnail.replace('thumb', typ))

	return data
}

fn parse_datetime(dt_string string) !DateTime {
	if !dt_string.contains(' ago') {
		return dt.parse(dt_string, '%d  %b  %Y')
	}

	num := f64(text.parse_int(value.slice(dt_string, 0, -5)))
	unit := v(dt_string).idx(-5)!.str()
	delta := if unit == 'h' { dt.timedelta(hours: -num) } else { dt.timedelta(days: -num) }
	date := dt.now().add(delta)!
	return DateTime{
		...date
		hour:   0
		minute: 0
		second: 0
	}
}

fn (mut x Motherless) gallery_title(gallery_id string, page string) !Value {
	return x.cache('motherless._extract_gallery_title-${gallery_id}', fn [gallery_id, page] () !Value {
		return v(extract_gallery_title(gallery_id, page))
	})!
}

fn extract_gallery_title(gallery_id string, page string) string {
	title := text.extr(text.extr(page, '<h1 class="content-title">', '</h1>'), 'From the gallery:',
		'<')
	if title != '' {
		return text.unescape(text.strip(title))
	}

	if page.contains(' href="/G${gallery_id}"') {
		return text.unescape(without_site(text.extr(page, '<title>', '<')))
	}

	return ''
}

fn (mut x Motherless) group_title(group_id string, page string) !Value {
	return x.cache('motherless._extract_group_title-${group_id}', fn [page] () !Value {
		return v(extract_group_title(page))
	})!
}

fn extract_group_title(page string) string {
	title := text.extr(text.extr(page, '<h1 class="group-bio-name">', '</h1>'), '>', '<')
	if title != '' {
		return text.unescape(text.strip(title))
	}

	return ''
}

// thumb_items sends the files of a gallery or a group.
fn (mut x Motherless) thumb_items(url string, category string) ! {
	page := x.request(url)!.text()
	data := x.extract_data(page, category)!

	x.pagination(page, fn [mut x, data, category] (thumb Value) ! {
		x.num++
		num := x.num
		mut file := parse_thumb_data(thumb.str())
		thumbnail := file.at('thumbnail')!

		file = x.extract_media(file.at('id')!.str())!

		uploader := file.get('uploader')
		file.update(data)
		file.set('num', num)
		file.set('thumbnail', thumbnail)
		file.set('uploader', uploader)
		if category == 'group' {
			file.set('group', file.at('group_id')!)
		}
		file_url := file.at('url')!.str()
		x.yield_directory(file)!
		x.yield_url(file_url, text.nameext_from_url(file_url, file))!
	})!
}

// MotherlessMedia is for a single image/video from motherless.xxx
struct MotherlessMedia {
	Motherless
}

fn (mut x MotherlessMedia) items() ! {
	file := x.extract_media(x.group(0))!
	url := file.at('url')!.str()
	x.yield_directory(file)!
	x.yield_url(url, text.nameext_from_url(url, file))!
}

// MotherlessGallery is for a motherless.xxx gallery
struct MotherlessGallery {
	Motherless
}

fn (mut x MotherlessGallery) items() ! {
	typ, gid := x.group(0), x.group(1)

	if typ == '' {
		data := v({
			'_extractor': 'MotherlessGalleryExtractor'
		})
		x.yield_queue('${x.root}/GI${gid}', data)!
		x.yield_queue('${x.root}/GV${gid}', data)!
		return
	}

	x.thumb_items('${x.root}/G${typ}${gid}', 'gallery')!
}

struct MotherlessGroup {
	Motherless
}

fn (mut x MotherlessGroup) items() ! {
	typ, gid := x.group(0), x.group(1)

	if typ == '' {
		data := v({
			'_extractor': 'MotherlessGroupExtractor'
		})
		x.yield_queue('${x.root}/gi/${gid}', data)!
		x.yield_queue('${x.root}/gv/${gid}', data)!
		return
	}

	x.thumb_items('${x.root}/g${typ}/${gid}', 'group')!
}
