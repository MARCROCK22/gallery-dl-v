// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.pornhub.com/
module pornhub

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?(?:[\w-]+\.)?pornhub\.com'

// site is what the classes have in common.
const site = Class{
	category: 'pornhub'
	root:     'https://www.pornhub.com'
}

pub const classes = [
	Class{
		...site
		name:          'PornhubGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{user}', '{gallery[id]} {gallery[title]}']
		filename_fmt:  '{num:>03}_{id}.{extension}'
		archive_fmt:   '{id}'
		pattern:       base_pattern + r'/album/(\d+)'
		example:       'https://www.pornhub.com/album/12345'
		new:           fn () Site {
			return &Gallery{}
		}
	},
	Class{
		...site
		name:          'PornhubGifExtractor'
		subcategory:   'gif'
		directory_fmt: ['{category}', '{user}', 'gifs']
		filename_fmt:  '{id} {title}.{extension}'
		archive_fmt:   '{id}'
		pattern:       base_pattern + r'/gif/(\d+)'
		example:       'https://www.pornhub.com/gif/12345'
		new:           fn () Site {
			return &Gif{}
		}
	},
	Class{
		...site
		name:        'PornhubUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + '/((?:channels|users|model|pornstar)/[^/?#]+)/?\$'
		example:     'https://www.pornhub.com/model/USER'
		new:         fn () Site {
			return &User{}
		}
	},
	Class{
		...site
		name:        'PornhubPhotosExtractor'
		subcategory: 'photos'
		pattern:     base_pattern + '/((?:channels|users|model|pornstar)/[^/?#]+)/(photos(?:/[^/?#]+)?)'
		example:     'https://www.pornhub.com/model/USER/photos'
		new:         fn () Site {
			return &Listing{ cls_name: 'PornhubGalleryExtractor', begin: 'id="albumphoto', path_: '/album/' }
		}
	},
	Class{
		...site
		name:        'PornhubGifsExtractor'
		subcategory: 'gifs'
		pattern:     base_pattern + '/((?:channels|users|model|pornstar)/[^/?#]+)/(gifs(?:/[^/?#]+)?)'
		example:     'https://www.pornhub.com/model/USER/gifs'
		new:         fn () Site {
			return &Listing{ cls_name: 'PornhubGifExtractor', begin: 'id="gif', path_: '/gif/' }
		}
	},
	Class{
		...site
		name:          'PornhubAssetExtractor'
		subcategory:   'asset'
		directory_fmt: ['{category}', '{user}']
		filename_fmt:  '{type} {id}.{extension}'
		archive_fmt:   '{user}/{type}/{id}'
		pattern:       base_pattern + '/((?:channels|users|model|pornstar)/[^/?#]+)/(?:avatar|ba(nner|ckground))'
		example:       'https://www.pornhub.com/model/USER/avatar'
		new:           fn () Site {
			return &Asset{}
		}
	},
]

// Pornhub is the base of the pornhub extractors.
struct Pornhub {
	extractor.Extractor
}

fn (mut x Pornhub) init() ! {
	x.cookies.set('accessAgeDisclaimerPH', '1', '.pornhub.com')
}

fn (mut x Pornhub) pagination(user string, path_ string, emit fn (string) !) ! {
	path := if path_.contains('/') { path_ } else { path_ + '/public' }

	mut url := '${x.root}/${user}/${path}/ajax'
	mut page := 1
	headers := {
		'Referer':          url[..url.len - 5]
		'X-Requested-With': 'XMLHttpRequest'
	}

	for {
		response := x.request(url,
			method:          'POST'
			headers:         headers
			params:          value.dict({
				'page': v(page)
			})
			allow_redirects: false
		)!

		if 300 <= response.status && response.status < 400 {
			location := response.headers.get('location') or {
				return value.new_error('KeyError', "'location'")
			}
			url = '${x.root}${location}/${path}/ajax'
			continue
		}

		emit(response.text())!

		page++
	}
}

// Gallery is for image galleries on pornhub.com
struct Gallery {
	Pornhub
mut:
	first string
	token string
}

fn (mut x Gallery) items() ! {
	data := x.metadata()!
	x.yield_directory(data)!
	for i, img in x.images()! {
		url := img.at('img_large')!
		image := value.dict({
			'url':     url
			'caption': img.at('caption')!
			'id':      v(text.parse_int(img.at('id')!))
			'views':   v(text.parse_int(img.at('times_viewed')!))
			'score':   v(text.parse_int(img.at('vote_percent')!))
			'num':     v(i + 1)
		})

		image.update(data)
		x.yield_url(url.str(), text.nameext_from_url(url.str(), image))!
	}
}

fn (mut x Gallery) metadata() !Value {
	gid := x.group(0)
	mut extr := text.extract_from(x.request('${x.root}/album/${gid}')!.text())

	page_title := extr.get('<title>', '</title>')
	x.token = extr.get('data-token="', '"')
	score := extr.get('<div id="albumGreenBar" style="width:', '"')
	views := extr.get('<div id="viewsPhotAlbumCounter">', '<')
	tags := extr.get('<div id="photoTagsBox"', '<script')
	x.first = extr.get('<a href="/photo/', '"')
	title, _, user := text.rpartition(page_title, ' - ')

	return value.dict({
		'user':    v(text.unescape(value.slice(user, 0, -14)))
		'gallery': value.dict({
			'id':    v(text.parse_int(gid))
			'title': v(text.unescape(title))
			'score': v(text.parse_int(score.all_before('%')))
			'views': v(text.parse_int(views.all_before(' ')))
			'tags':  v(text.split_html(tags)#[2..])
		})
	})
}

fn (mut x Gallery) images() ![]Value {
	gid := x.group(0)
	url := '${x.root}/api/v1/album/${gid}/show_album_json'
	data := x.request_json(url,
		params: value.dict({
			'token': v(x.token)
		})
	)!

	images := data.get('photos')
	if !images.truthy() {
		return exception.authorization()
	}
	return x.sorted(images) or {
		if exception.name(err) != 'KeyError' {
			return err
		}
		x.log.warning('${gid}: Unable to ensure correct file order')
		return images.values()
	}
}

// sorted follows the 'next' of every image, back to the first one.
fn (x &Gallery) sorted(images Value) ![]Value {
	mut key := x.first
	mut results := []Value{}
	for {
		img := images.at(key)!
		results << img
		key = img.at('next')!.str()
		if key == x.first {
			break
		}
	}
	return results
}

// Gif is for pornhub.com gifs
struct Gif {
	Pornhub
}

fn (mut x Gif) items() ! {
	gid := x.group(0)
	mut extr := text.extract_from(x.request('${x.root}/gif/${gid}')!.text())

	gif := value.dict({
		'id':        v(gid)
		'tags':      v(extr.get("data-context-tag='", "'").split(','))
		'title':     v(extr.get('"name": "', '"'))
		'url':       v(extr.get('"contentUrl": "', '"'))
		'date':      v(dt.parse_iso(extr.get('"uploadDate": "', '"')))
		'viewkey':   v(extr.get('From this video: <a href="/view_video.php?viewkey=', '"'))
		'timestamp': v(extr.get('lass="directLink tstamp" rel="nofollow">', '<'))
		'user':      v(text.remove_html(extr.get('Created by:', '</div>')))
	})

	x.yield_directory(gif)!
	url := gif.get('url').str()
	x.yield_url(url, text.nameext_from_url(url, gif))!
}

// User is for a pornhub user
struct User {
	Pornhub
}

fn (mut x User) items() ! {
	base := '${x.root}/${x.group(0)}/'
	x.dispatch_extractors([
		['PornhubAssetExtractor', base + 'avatar', 'avatar'],
		['PornhubAssetExtractor', base + 'background', 'background'],
		['PornhubPhotosExtractor', base + 'photos'],
		['PornhubGifsExtractor', base + 'gifs'],
	],
		default: ['photos']
	)!
}

// Listing is for all galleries of a pornhub user, or a user's gifs
struct Listing {
	Pornhub
	cls_name string // of the extractor for an item
	begin    string // what is before the ID of an item
	path_    string // of an item
}

fn (mut x Listing) items() ! {
	data := value.dict({
		'_extractor': v(x.cls_name)
	})
	base := x.root + x.path_
	x.pagination(x.group(0), x.group(1), fn [mut x, data, base] (page string) ! {
		ids := text.extract_iter(page, x.begin, '"')
		for gid in ids {
			x.yield_queue(base + gid, data)!
		}
		if ids.len == 0 {
			return value.stop_iteration()
		}
	}) or { value.stopped(err)! }
}

// Asset is for a pornhub user's avatar & banner
struct Asset {
	Pornhub
}

fn (mut x Asset) setup() ! {
	x.set_category(x.cls.category, if x.group(1) != '' { 'background' } else { 'avatar' })
}

fn (mut x Asset) items() ! {
	page := x.request('${x.root}/${x.group(0)}')!.text()

	offset, needle := if x.group(1) != '' {
		5, 'coverPictureDefault'
	} else {
		6, 'getAvatar'
	}

	mut src := text.extr(page, 'id="${needle}" src="', '"')
	if src == '' {
		return
	}
	src = text.unescape(src)
	id := if src.count('/') >= 8 {
		value.slice(text.rsplit(src, '/', 2)[1], offset)
	} else {
		start := (src.last_index(')') or { -1 }) + 1
		if end := src.last_index('.') {
			if start < end { src[start..end] } else { '' }
		} else {
			value.slice(src[start..], 0, -1) // upstream's src[start:-1]
		}
	}
	_, _, user := text.partition(text.extr(page, '<h1', '<'), '>')
	data := text.nameext_from_url(src, value.dict({
		'id':   v(id)
		'type': v(x.subcategory)
		'user': v(text.strip(user))
	}))
	x.yield_directory(data)!
	x.yield_url(src, data)!
}
