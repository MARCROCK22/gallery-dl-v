// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.imagepond.net/
module imagepond

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?imagepond\.net'

// site is what the classes have in common.
const site = Class{
	category:      'imagepond'
	basecategory:  'chevereto'
	parent:        true
	directory_fmt: ['{category}', '{user}', '{album}']
	archive_fmt:   '{id}'
	root:          'https://www.imagepond.net'
}

pub const classes = [
	Class{
		...site
		name:        'ImagepondFileExtractor'
		subcategory: 'file'
		pattern:     base_pattern + '(/(?:i(?:mg|mage)?|videos?)/[^/?#]+)'
		example:     'https://www.imagepond.net/i/ID'
		new:         fn () Site {
			return &ImagepondFile{}
		}
	},
	Class{
		...site
		name:        'ImagepondAlbumExtractor'
		subcategory: 'album'
		pattern:     base_pattern + '/a(?:lbum)?/(.+)'
		example:     'https://www.imagepond.net/a/ID'
		new:         fn () Site {
			return &ImagepondAlbum{}
		}
	},
	Class{
		...site
		name:        'ImagepondUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?:user/)?(.+)'
		example:     'https://www.imagepond.net/user/USER'
		new:         fn () Site {
			return &ImagepondUser{}
		}
	},
]

// Imagepond is the base of the imagepond extractors.
struct Imagepond {
	extractor.Extractor
}

fn no_callback(page string) {}

// pagination emits the URLs of files, or what the first group of `pattern` matches, if there is one.
fn (mut x Imagepond) pagination(first string, callback fn (page string), pattern string, emit Emit) ! {
	mut page := x.request(first)!.text()

	callback(page)

	for {
		items := if pattern == '' {
			text.extract_iter(page, "'javascript:void(0)' : '", "'")
		} else {
			re.re(pattern).findall(page)
		}
		for item in items {
			emit(v(item))!
		}

		pos := page.index(' rel="next"') or { break }
		start := page[..pos].last_index('<') or { break }
		end := text.index(page, '>', pos) or { page.len - 1 }
		url := text.extr(page[start..end], 'href="', '"')
		if url == '' {
			break
		}
		page = x.request(text.unescape(url))!.text()
	}
}

struct ImagepondFile {
	Imagepond
}

fn (mut x ImagepondFile) items() ! {
	url := x.root + x.group(0)
	response := x.request(url)!
	mut extr := text.extract_from(response.text())

	title := text.unescape(extr.get('property="og:title" content="', '"'))
	typ := extr.get('property="og:type" content="', '"')
	file_id := response.url.all_after_last('/')

	// V bug: https://github.com/vlang/v/issues/35898 (`Value{}`)
	mut file := value.none_
	if typ == '' {
		// 'Content Expired' pages have no metadata,
		// but their thumbnail URL still redirects to the original file
		location := x.request_location('${x.root}/i/${file_id}/thumb/300')!

		name := text.filename_from_url(location)
		if name.contains('_thumb.') || re.re(r'thumb_\d+_').match_(name) != none
			|| re.re(r'https://media\d*.imagepond.net').match_(location) == none {
			msg := text.unescape(extr.get('<title>', '<'))
			return exception.abort('${file_id}: ${if msg != '' {
				msg
			} else {
				'Unable to find media'
			}}')
		}

		file = v({
			'url':   location
			'id':    file_id
			'title': ''
			'type':  if location.contains('/videos/') { 'video' } else { 'image' }
		})
	} else if typ == 'image' {
		file = value.dict({
			'type':   v('image')
			'url':    v(extr.get('property="og:image" content="', '"'))
			'width':  v(text.parse_int(extr.get('property="og:image:width" content="', '"')))
			'height': v(text.parse_int(extr.get('property="og:image:height" content="', '"')))
		})
	} else {
		file = value.dict({
			'type':      v('video')
			'url':       v(extr.get('property="og:video" content="', '"'))
			'mime':      v(extr.get('property="og:video:type" content="', '"'))
			'width':     v(text.parse_int(extr.get('property="og:video:width" content="', '"')))
			'height':    v(text.parse_int(extr.get('property="og:video:height" content="', '"')))
			'thumbnail': v(extr.get('property="og:image" content="', '"'))
		})
		extr.get('<span class="uppercase', '</span>')
		min, _, sec := text.partition(extr.get('<span>', '</span>'), ':')
		file.set('duration', text.parse_int(min) * 60 + text.parse_int(sec))
	}

	file.set('id', file_id)
	file.set('title', title)
	file.set('date', dt.parse(extr.get('<span class="hidden sm:inline">', '<'), '%b %d, %Y'))
	file.set('user', extr.get('/user/', '"'))

	aid := extr.get('/a/', '"')
	if aid != '' {
		_, _, album := text.partition(extr.get('<span ', '<'), '>')
		file.set('album', text.unescape(album))
		file.set('album_id', aid)
	} else {
		file.set('album', '')
		file.set('album_id', '')
	}

	file_url := file.get('url').str()
	text.nameext_from_url(file_url, file)
	if !file.has('mime') {
		file.set('mime', '${file.get('type')}/${file.get('extension')}')
	}
	x.yield_directory(file)!
	x.yield_url(file_url, file)!
}

struct ImagepondAlbum {
	Imagepond
mut:
	num int
}

fn (mut x ImagepondAlbum) items() ! {
	url := '${x.root}/a/${x.group(0)}'

	data := v({
		'_extractor': 'ImagepondFileExtractor'
	})
	x.pagination(url, fn [mut x] (page string) {
		x.extract_metadata_album(page)
	}, '', fn [mut x, data] (item_url Value) ! {
		x.num++
		num := x.num
		x.kwdict.set('num', num)
		x.yield_queue(item_url.str(), data)!
	})!
}

fn (mut x ImagepondAlbum) extract_metadata_album(page string) {
	kwdict := x.kwdict
	title, pos := text.extract(page, '<h1', '<')
	kwdict.set('album', text.unescape(if title.contains('>') { title.all_after('>') } else { title }))
	count, _ := text.extract(page, '<span>', ' ', pos)
	kwdict.set('count', text.parse_int(count))
}

struct ImagepondUser {
	Imagepond
}

fn (mut x ImagepondUser) items() ! {
	url := '${x.root}/user/${x.group(0)}'

	base := x.root + '/i/'
	data_file := v({
		'_extractor': 'ImagepondFileExtractor'
	})
	x.pagination(url, no_callback, r'/i/([^/?#"]+)"', fn [mut x, base, data_file] (path Value) ! {
		x.yield_queue(base + path.str(), data_file)!
	})!
}
