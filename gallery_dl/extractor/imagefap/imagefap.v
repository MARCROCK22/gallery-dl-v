// Copyright 2016-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.imagefap.com/
module imagefap

import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.|beta\.)?imagefap\.com'

// site is what the classes have in common.
const site = Class{
	category:         'imagefap'
	directory_fmt:    ['{category}', '{gallery_id} {title}']
	filename_fmt:     '{category}_{gallery_id}_{num:?/_/>04}{filename}.{extension}'
	archive_fmt:      '{gallery_id}_{image_id}'
	root:             'https://www.imagefap.com'
	request_interval: '2.0-4.0'
}

pub const classes = [
	Class{
		...site
		name:        'ImagefapGalleryExtractor'
		subcategory: 'gallery'
		pattern:     base_pattern + r'/(?:gallery\.php\?gid=|gallery/|pictures/)(\d+)'
		example:     'https://www.imagefap.com/gallery/12345'
		new:         fn () Site {
			return &ImagefapGallery{}
		}
	},
	Class{
		...site
		name:        'ImagefapImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/photo/(\d+)'
		example:     'https://www.imagefap.com/photo/12345'
		new:         fn () Site {
			return &ImagefapImage{}
		}
	},
	Class{
		...site
		name:        'ImagefapFolderExtractor'
		subcategory: 'folder'
		pattern:     base_pattern + r'/(?:organizer/|(?:usergallery\.php\?user(id)?=([^&#]+)&|profile/([^/?#]+)/galleries\?)folderid=(?!0\b))(\d+|-1)'
		example:     'https://www.imagefap.com/organizer/12345'
		new:         fn () Site {
			return &ImagefapFolder{}
		}
	},
	Class{
		...site
		name:        'ImagefapUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(?:profile(?:\.php\?user=|/)([^/?#]+)(?:/galleries(?:\?folderid=0)?)?|usergallery\.php\?userid=(\d+))(?:$|#)'
		example:     'https://www.imagefap.com/profile/USER'
		new:         fn () Site {
			return &ImagefapUser{}
		}
	},
]

// Imagefap is the base of the imagefap extractors.
struct Imagefap {
	extractor.Extractor
}

fn (mut x Imagefap) init() ! {
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		return x.checked_request(url, a)!
	}
}

// checked_request is request() of upstream's class.
fn (mut x Imagefap) checked_request(url string, a RequestArgs) !&http.Response {
	response := x.base_request(url, a)!

	if response.history.len > 0 && response.url.ends_with('/human-verification') {
		x.log.warning("HTTP redirect to '${response.url}'")
		mut msg := text.extr(response.text(), '<div class="mt-4', '<')
		if msg != '' {
			_, _, msg = text.partition(msg, '>')
			return exception.abort("'${text.split_ws(msg).join(' ')}'")
		}
	}

	return response
}

struct ImagefapGallery {
	Imagefap
mut:
	gid      string
	image_id string
	count    i64
}

fn (mut x ImagefapGallery) items() ! {
	x.gid = x.group(0)
	url := '${x.root}/gallery/${x.gid}'
	page := x.request(url)!.text()
	data := x.get_job_metadata(page)
	x.yield_directory(data)!
	x.get_images(fn [mut x, data] (image Value) ! {
		data.update(image.idx(1)!)
		x.yield_url(image.idx(0)!.str(), data)!
	})!
}

// get_job_metadata collects metadata for extractor-job.
fn (mut x ImagefapGallery) get_job_metadata(page string) Value {
	mut extr := text.extract_from(page)

	data := value.dict({
		'gallery_id':  v(text.parse_int(x.gid))
		'uploader':    v(extr.get('porn picture gallery by ', ' to see hottest'))
		'title':       v(text.unescape(extr.get('<title>', '<')))
		'description': v(text.unescape(after(extr.get('id="gdesc_text"', '<'), '>')))
		'categories':  v(every_second(text.split_html(extr.get('id="cnt_cats"', '</div>'))))
		'tags':        v(every_second(text.split_html(extr.get('id="cnt_tags"', '</div>'))))
		'count':       v(text.parse_int(extr.get(' 1 of ', ' pics"')))
	})

	x.image_id = extr.get('id="img_ed_', '"')
	x.count = data.get('count').int()

	return data
}

// after is Python's s.partition(sep)[2].
fn after(s string, sep string) string {
	_, _, rest := text.partition(s, sep)
	return rest
}

// every_second is Python's a[1::2].
fn every_second(a []string) []string {
	mut res := []string{}
	for i := 1; i < a.len; i += 2 {
		res << a[i]
	}
	return res
}

// get_images collects image-urls and -metadata.
fn (mut x ImagefapGallery) get_images(emit Emit) ! {
	url := '${x.root}/photo/${x.image_id}/'
	mut idx := 0
	params := value.dict({
		'gid':     v(x.gid)
		'idx':     v(idx)
		'partial': v('true')
	})
	headers := {
		'Content-Type':     'application/x-www-form-urlencoded'
		'X-Requested-With': 'XMLHttpRequest'
		'Referer':          '${url}?pgid=&gid=${x.image_id}&page=0'
	}

	mut num := 0
	mut seen := map[i64]bool{}
	total := x.count
	for {
		page := x.request(url, params: params, headers: headers)!.text()

		mut cnt := 0
		for image_url in text.extract_iter(page, '<a href="', '"') {
			cnt++
			data := text.nameext_from_url(image_url)
			image_id := text.parse_int(data.get('filename'))
			if image_id !in seen {
				seen[image_id] = true
				num++
				data.set('num', num)
				data.set('image_id', image_id)
				emit(extractor.image(image_url, data))!
			}
		}

		if cnt == 0 || (cnt < 24 && num >= total) {
			return
		}
		idx += cnt
		params.set('idx', idx)
	}
}

struct ImagefapImage {
	Imagefap
}

fn (mut x ImagefapImage) items() ! {
	url, data := x.get_image()!
	x.yield_directory(data)!
	x.yield_url(url, data)!
}

fn (mut x ImagefapImage) get_image() !(string, Value) {
	page_url := '${x.root}/photo/${x.group(0)}/'
	page := x.request(page_url)!.text()

	mut pos := 0
	mut url, mut image_id, mut gallery_id := '', '', ''
	url, pos = text.extract(page, 'original="', '"')
	image_id, pos = text.extract(page, 'id="imageid_input" value="', '"', pos)
	gallery_id, pos = text.extract(page, 'id="galleryid_input" value="', '"', pos)
	info := x.extract_jsonld(page)!

	return url, text.nameext_from_url(url, value.dict({
		'title':      v(text.unescape(info.at('name')!.str()))
		'uploader':   info.at('author')!
		'date':       info.at('datePublished')!
		'width':      v(text.parse_int(info.at('width')!))
		'height':     v(text.parse_int(info.at('height')!))
		'gallery_id': v(text.parse_int(gallery_id))
		'image_id':   v(text.parse_int(image_id))
	}))
}

struct ImagefapFolder {
	Imagefap
}

fn (mut x ImagefapFolder) items() ! {
	x.galleries(fn [mut x] (gallery Value) ! {
		gallery_id := gallery.idx(0)!.str()
		url := '${x.root}/gallery/${gallery_id}'
		data := v({
			'gallery_id': gallery_id
			'title':      text.unescape(gallery.idx(1)!.str())
			'folder':     text.unescape(gallery.idx(2)!.str())
			'_extractor': 'ImagefapGalleryExtractor'
		})
		x.yield_queue(url, data)!
	})!
}

// galleries emits gallery IDs and titles of a folder.
fn (mut x ImagefapFolder) galleries(emit Emit) ! {
	id, user, profile, folder_id := x.has_group(0), x.group(1), x.group(2), x.group(3)

	mut folder_name := ''
	mut url := ''
	if folder_id == '-1' {
		folder_name = 'Uncategorized'
		if id {
			url = '${x.root}/usergallery.php?userid=${user}&folderid=-1'
		} else {
			// `user or profile` is None for '/organizer/-1'
			name := if user != '' {
				user
			} else if x.has_group(2) {
				profile
			} else {
				'None'
			}
			url = '${x.root}/profile/${name}/galleries?folderid=-1'
		}
	} else {
		url = '${x.root}/organizer/${folder_id}/'
	}

	mut num := 0
	params := value.dict({
		'page': v(num)
	})
	mut extr := text.extract_from(x.request(url, params: params)!.text())
	if folder_id != '-1' {
		folder_name = extr.get("class'blk_galleries'><b>", '</b>')
	}

	for {
		mut cnt := 0

		for {
			gid := extr.get(' id="gid-', '"')
			if gid == '' {
				break
			}
			emit(v([gid, extr.get('<b>', '<'), folder_name]))!
			cnt++
		}

		if cnt < 20 {
			break
		}
		num++
		params.set('page', num)
		extr = text.extract_from(x.request(url, params: params)!.text())
	}
}

struct ImagefapUser {
	Imagefap
mut:
	user string
}

fn (mut x ImagefapUser) items() ! {
	data := v({
		'_extractor': 'ImagefapFolderExtractor'
	})

	x.folders(fn [mut x, data] (folder Value) ! {
		folder_id := folder.str()
		url := if folder_id == '-1' {
			'${x.root}/profile/${x.user}/galleries?folderid=-1'
		} else {
			'${x.root}/organizer/${folder_id}/'
		}
		x.yield_queue(url, data)!
	})!
}

// folders emits the folder IDs of a user.
fn (mut x ImagefapUser) folders(emit Emit) ! {
	user, user_id := x.group(0), x.group(1)
	base := if user != '' {
		'${x.root}/profile/${user}/galleries'
	} else {
		'${x.root}/usergallery.php?userid=${user_id}'
	}
	mut pnum := 0
	params := value.dict({
		'page': v(pnum)
	})

	for {
		response := x.request(base, params: params)!

		if pnum == 0 {
			url := response.url.all_before('?')
			x.user = text.rsplit(url, '/', 2)[1]
		}

		page := response.text()
		mut folders := text.extr(page, ' id="tgl_all" value="', '"').trim_right('|').split('|')
		if folders.last() == '-1' {
			last := folders.pop()
			if pnum == 0 {
				folders.insert(0, last)
			}
		} else if folders[0] == '' {
			break
		}
		for folder in folders {
			emit(v(folder))!
		}

		pnum++
		params.set('page', pnum)
		if !page.contains('href="?page=${pnum}">${pnum + 1}</a>') {
			break
		}
	}
}
