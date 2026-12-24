// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://vk.com/
module vk

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https://)?(?:www\.|m\.)?vk\.(com|ru)'

// site is what the classes have in common.
const site = Class{
	category:         'vk'
	filename_fmt:     '{id}.{extension}'
	archive_fmt:      '{user[id]}_{id}'
	root:             'https://vk.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'VkPhotosExtractor'
		subcategory:   'photos'
		directory_fmt: ['{category}', '{user[name]|user[id]}']
		pattern:       base_pattern + r'/(?:(?:albums|photos|id)(-?\d+)|(?!(?:album|tag|wall)-?\d+_?)([^/?#]+))'
		example:       'https://vk.com/id12345'
		new:           fn () Site {
			return &VkPhotos{}
		}
	},
	Class{
		...site
		name:          'VkAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{user[id]}', '{album[id]}']
		pattern:       base_pattern + r'/album(-?\d+)_(\d+)$'
		example:       'https://vk.com/album12345_00'
		new:           fn () Site {
			return &VkAlbum{}
		}
	},
	Class{
		...site
		name:          'VkTaggedExtractor'
		subcategory:   'tagged'
		directory_fmt: ['{category}', '{user[id]}', 'tags']
		pattern:       base_pattern + r'/tag(-?\d+)$'
		example:       'https://vk.com/tag12345'
		new:           fn () Site {
			return &VkTagged{}
		}
	},
	Class{
		...site
		name:          'VkWallPostExtractor'
		subcategory:   'wall-post'
		directory_fmt: ['{category}', '{user[id]}', 'wall']
		filename_fmt:  '{wall[id]}_{num}.{extension}'
		pattern:       base_pattern + r'/wall(-?\d+)_(\d+)'
		example:       'https://vk.com/wall12345_123'
		new:           fn () Site {
			return &VkWallPost{}
		}
	},
]

// Vk is the base of the vk extractors.
struct Vk {
	extractor.Extractor
mut:
	offset i64
}

// PhotoSite is a site whose items() is photo_items().
interface PhotoSite {
	Site
mut:
	photos(emit Emit) !
	metadata() !Value
}

fn (mut x Vk) initialize() ! {
	mut domain := x.config('domain', v('auto')).str()
	if domain == 'auto' {
		domain = 'vk.' + x.group(0)
	}
	x.root = 'https://' + domain
	x.cookies_domain = '.' + domain
}

fn (mut x Vk) init() ! {
	x.offset = text.parse_int(x.config('offset'))
}

fn (mut x Vk) finalize(status int) ! {
	if status != 0 && x.offset != 0 {
		x.log.info("Use '-o offset=${x.offset}' to continue downloading from the current position")
	}
}

fn (mut x Vk) skip_files(num int) !int {
	x.offset += num
	return num
}

// photo_items is VkExtractor.items().
fn photo_items(mut s PhotoSite) ! {
	mut x := s.base()
	imp := re.re(r'/imp[fg]/')

	data := s.metadata()!
	x.yield_directory(data)!

	s.photos(fn [mut x, data, imp] (photo Value) ! {
		mut size := ''
		for c in 'wzyxrqpo' {
			if photo.has(c.ascii_str() + '_') {
				size = c.ascii_str() + '_'
				break
			}
		}
		if size == '' || !photo.has(size + 'src') {
			x.log.warning('no photo URL found (${photo.get('id')})')
			return
		}
		mut url := photo.get(size + 'src').str()

		url_sub, count := imp.subn('/', url.all_before('?'))
		if count > 0 {
			photo.set('_fallback', [url])
			url = url_sub
		}
		photo.set('url', url)

		entry := photo.at(size)!
		dimensions := entry.iter() or {
			return value.new_error('TypeError', 'cannot unpack non-iterable ${entry.full_type_name()} object')
		}
		if dimensions.len == 3 {
			photo.set('width', dimensions[1])
			photo.set('height', dimensions[2])
		} else {
			// photo without width/height entries (#2535)
			photo.set('width', 0)
			photo.set('height', 0)
		}

		photo.set('id', photo.at('id')!.str().all_after_last('_'))
		photo.set('date', dt.parse_ts(text.extr(photo.at('date')!.s, 'data-date="', '"')))
		photo.set('description', text.unescape(text.extr(photo.get('desc').s, '>', '<')))
		photo.update(data)

		text.nameext_from_url(url, photo)
		x.yield_url(url, photo)!
	})!
}

@[params]
struct PaginationArgs {
	asc bool // the default order is not 'desc', but 'asc'
}

fn (mut x Vk) pagination(photos_id string, emit Emit, a PaginationArgs) ! {
	url := x.root + '/al_photos.php'

	headers := {
		'X-Requested-With': 'XMLHttpRequest'
		'Origin':           x.root
		'Referer':          '${x.root}/${photos_id}'
	}

	order := x.config('order')
	reverse := order.truthy() && match value.slice(order.str(), 0, 1) {
		'a' { !a.asc }
		'd' { a.asc }
		'r' { true }
		else { false }
	}

	data := value.dict({
		'act':       v('show')
		'al':        v('1')
		'direction': v('1')
		'list':      v(if reverse { photos_id + '/rev' } else { photos_id })
		'offset':    v(x.offset)
	})

	for {
		response := x.request(url, method: 'POST', headers: headers, data: data)!
		if response.history.len > 0 && response.url.contains('/challenge.html') {
			return exception.abort("HTTP redirect to 'challenge' page:\n" + response.url)
		}

		payload := response.json()!.at('payload')!.idx(1)!
		if payload.len() < 4 {
			x.log.debug(payload.str())
			message := payload.idx(0)!
			return exception.authorization(if message.truthy() {
				text.unescape(message.str())
			} else {
				''
			})
		}

		total := payload.idx(1)!.int()
		mut photos := payload.idx(3)!.arr()

		for i, photo in photos {
			photo.set('num', x.offset + i + 1)
			photo.set('count', total)
		}

		offset_next := x.offset + photos.len
		if offset_next >= total {
			// the last chunk of photos also contains the first few photos
			// again if 'total' is not a multiple of 10
			extra := int(offset_next - total)
			photos = photos[..if extra < photos.len { photos.len - extra } else { 0 }].clone()

			for photo in photos {
				emit(photo)!
			}
			x.offset = 0
			return
		}

		for photo in photos {
			emit(photo)!
		}
		x.offset = offset_next
		data.set('offset', x.offset)
	}
}

// VkPhotos is for photos from a vk user.
struct VkPhotos {
	Vk
mut:
	user_id   string
	user_name string
}

fn (mut x VkPhotos) setup() ! {
	x.user_id, x.user_name = x.group(1), x.group(2)
}

fn (mut x VkPhotos) items() ! {
	photo_items(mut x)!
}

fn (mut x VkPhotos) photos(emit Emit) ! {
	x.pagination('photos' + x.user_id, emit)!
}

fn (mut x VkPhotos) metadata() !Value {
	if x.user_id != '' {
		prefix := if x.user_id[0] == `-` { 'public' } else { 'id' }
		return x.extract_profile('${x.root}/${prefix}${x.user_id.trim_left('-')}')!
	}
	data := x.extract_profile('${x.root}/${x.user_name}')!
	x.user_id = data.at('user', 'id')!.str()
	return data
}

fn (mut x VkPhotos) extract_profile(url string) !Value {
	page := x.request(url)!.text()
	mut extr := text.extract_from(page)

	user := value.dict({
		'id':   v(extr.get('property="og:url" content="https://vk.com/id', '"'))
		'nick': v(text.unescape(extr.get('<title>', ' | VK</title>')))
		'info': v(text.unescape(extr.get(',"activity":"', '","')).replace('\\/', '/'))
		'name': v(extr.get('href="https://m.vk.com/', '"'))
	})

	if user.get('id').truthy() {
		user.set('group', false)
	} else {
		user.set('group', true)
		user.set('id', extr.get('data-from-id="', '"'))
	}

	return value.dict({
		'user': user
	})
}

// VkAlbum is for a vk album.
struct VkAlbum {
	Vk
}

fn (mut x VkAlbum) items() ! {
	photo_items(mut x)!
}

fn (mut x VkAlbum) photos(emit Emit) ! {
	user_id, album_id := x.group(1), x.group(2)
	x.pagination('album${user_id}_${album_id}', emit, asc: true)!
}

fn (mut x VkAlbum) metadata() !Value {
	user_id, album_id := x.group(1), x.group(2)

	page := x.request('${x.root}/album${user_id}_${album_id}')!.text()
	desc := text.extr(page, 'name="og:description" value="', '"')
	parts := text.rsplit(desc, ' - ', 2)
	if parts.len != 3 {
		mut msg := text.extr(page, '<div class="message_page_title">Error</div>', '</div>')
		if msg != '' {
			msg = " ('${value.slice(text.remove_html(msg), 0, -5)}')"
		}
		x.log.warning('${user_id}_${album_id}: Failed to extract metadata${msg}')
		return value.dict({
			'user':  v({
				'id': user_id
			})
			'album': v({
				'id': album_id
			})
		})
	}
	album_name, user_name, photos := parts[0], parts[1], parts[2]

	return value.dict({
		'user':  value.dict({
			'id':    v(user_id)
			'nick':  v(text.unescape(user_name))
			'name':  v(text.unescape(text.extr(page, 'class="ui_crumb" href="/', '"')))
			'group': v(user_id[0] == `-`)
		})
		'album': value.dict({
			'id':    v(album_id)
			'name':  v(text.unescape(album_name))
			'count': v(text.parse_int(value.slice(photos, 0, -7)))
		})
	})
}

// VkTagged is for vk tagged photos.
struct VkTagged {
	Vk
mut:
	user_id string
}

fn (mut x VkTagged) setup() ! {
	// upstream's match[1], which has been the end of the domain since vk.ru is supported
	x.user_id = x.group(0)
}

fn (mut x VkTagged) items() ! {
	photo_items(mut x)!
}

fn (mut x VkTagged) photos(emit Emit) ! {
	x.pagination('tag' + x.user_id, emit)!
}

fn (mut x VkTagged) metadata() !Value {
	return value.dict({
		'user': v({
			'id': x.user_id
		})
	})
}

// VkWallPost is for a vk wall post.
struct VkWallPost {
	Vk
}

fn (mut x VkWallPost) items() ! {
	photo_items(mut x)!
}

fn (mut x VkWallPost) photos(emit Emit) ! {
	user_id, wall_id := x.group(1), x.group(2)
	x.pagination('wall${user_id}_${wall_id}', emit)!
}

fn (mut x VkWallPost) metadata() !Value {
	user_id, wall_id := x.group(1), x.group(2)

	page := x.request('${x.root}/wall${user_id}_${wall_id}')!.text()
	mut desc := text.extr(page, 'data-testid="post_description">', '</div>')
	if desc == '' {
		desc = text.extr(page, 'name="description" content="', '"')
	}

	return value.dict({
		'user': v({
			'id': user_id
		})
		'wall': v({
			'id':          wall_id
			'description': text.unescape(desc)
		})
	})
}
