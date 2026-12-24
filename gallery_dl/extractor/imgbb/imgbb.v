// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imgbb.com/
module imgbb

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category:       'imgbb'
	directory_fmt:  ['{category}', '{user[name]:?//}{user[id]:? (/)/}', '{album[title]} ({album[id]})']
	filename_fmt:   '{title} ({id}).{extension}'
	archive_fmt:    '{user[id]} {id}'
	root:           'https://ibb.co'
	cookies_domain: '.imgbb.com'
}

pub const classes = [
	Class{
		...site
		name:        'ImgbbAlbumExtractor'
		subcategory: 'album'
		pattern:     r'(?:https?://)?ibb\.co/album/([^/?#]+)/?(?:\?([^#]+))?'
		example:     'https://ibb.co/album/ID'
		new:         fn () Site {
			return &ImgbbAlbum{}
		}
	},
	Class{
		...site
		name:        'ImgbbImageExtractor'
		subcategory: 'image'
		pattern:     r'(?:https?://)?ibb\.co/([^/?#]+)'
		example:     'https://ibb.co/ID'
		new:         fn () Site {
			return &ImgbbImage{}
		}
	},
	Class{
		...site
		name:          'ImgbbUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user[name]} ({user[id]})']
		pattern:       r'(?:https?://)?([\w-]+)\.imgbb\.com/?(?:\?([^#]+))?'
		example:       'https://USER.imgbb.com'
		new:           fn () Site {
			return &ImgbbUser{}
		}
	},
]

const cookies_names = ['PHPSESSID', 'LID']

// Imgbb is the base of the imgbb extractors.
struct Imgbb {
	extractor.Extractor
}

// ImgbbSite is a site whose items() is image_items().
interface ImgbbSite {
	Site
mut:
	// posts emits the images.
	posts(emit Emit) !
}

// image_items is upstream's ImgbbExtractor.items().
fn image_items(mut s ImgbbSite) ! {
	mut x := s.base()
	s.login()!

	s.posts(fn [mut x] (image Value) ! {
		url := image.at('url')!.str()
		text.nameext_from_url(url, image)
		x.yield_directory(image)!
		x.yield_url(url, image)!
	})!
}

fn (mut x Imgbb) login() ! {
	if x.cookies_check(cookies_names) {
		return
	}

	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('imgbb._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		},
			exp: 365 * 86400
			mem: false
		)!)
	}
}

fn (mut x Imgbb) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	url := 'https://imgbb.com/login'
	page := x.request(url)!.text()
	token := text.extr(page, 'name="auth_token" value="', '"')

	headers := {
		'Referer': url
	}
	data := v({
		'auth_token':    token
		'login-subject': username
		'password':      password
	})
	response := x.request(url, method: 'POST', headers: headers, data: data)!

	if response.history.len == 0 {
		return exception.authentication()
	}
	return extractor.cookie_jar(x.cookies)
}

fn (mut x Imgbb) pagination(first string, url string, params Value, emit Emit) ! {
	mut page := first
	seek, seek_end := text.extract(page, 'data-seek="', '"')
	token, token_end := text.extract(page, 'PF.obj.config.auth_token="', '"', seek_end)
	resource, resource_end := text.extract(page, 'CHV.obj.resource=', '};', token_end)
	if resource_end == token_end {
		return value.new_error('TypeError', "unsupported operand type(s) for +: 'NoneType' and 'str'")
	}
	x.kwdict.set('user', util.json_loads(resource + '}')!.get('user'))

	headers := {
		'Accept':           'application/json, text/javascript, */*; q=0.01'
		'X-Requested-With': 'XMLHttpRequest'
		'Origin':           x.root
		'Sec-Fetch-Dest':   'empty'
		'Sec-Fetch-Mode':   'cors'
		'Sec-Fetch-Site':   'same-origin'
	}

	mut num := 2
	mut data := value.none_
	for {
		for obj in text.extract_iter(page, "data-object='", "'") {
			post := util.json_loads(text.unquote(obj))!
			image := post.at('image')!
			name, filename := image.at('name')!, image.at('filename')!
			image.set('filename', name)
			image.set('name', filename)
			image.set('id', post.at('id_encoded')!)
			image.set('title', post.at('title')!)
			image.set('width', text.parse_int(post.at('width')!))
			image.set('height', text.parse_int(post.at('height')!))
			image.set('size', text.parse_int(image.at('size')!))
			emit(image)!
		}

		if data.truthy() {
			next := data.at('seekEnd')!
			if !next.truthy() || params.at('seek')! == next {
				return
			}
			params.set('seek', next)
			num++
			params.set('page', num)
		} else if seek == '' || !page.contains('class="pagination-next"') {
			return
		} else {
			params.set('action', 'list')
			params.set('page', num)
			params.set('seek', seek)
			params.set('auth_token', if token_end == seek_end { value.none_ } else { v(token) })
		}

		data = x.request_json(url, method: 'POST', headers: headers, data: params)!
		page = data.at('html')!.str()
	}
}

struct ImgbbAlbum {
	Imgbb
}

fn (mut x ImgbbAlbum) items() ! {
	image_items(mut x)!
}

fn (mut x ImgbbAlbum) posts(emit Emit) ! {
	album_id, qs := x.group(0), x.group(1)
	url := '${x.root}/album/${album_id}'
	params := text.parse_query(qs)
	page := x.request(url, params: params)!.text()
	mut extr := text.extract_from(page)

	album := value.dict({
		'url':         v(extr.get('property="og:url" content="', '"'))
		'title':       v(text.unescape(extr.get('property="og:title" content="', '"')))
		'description': v(text.unescape(extr.get('property="og:description" content="', '"')))
		'id':          v(extr.get('data-text="album-name" href="https://ibb.co/album/', '"'))
		'count':       v(text.parse_int(extr.get('data-text="image-count">', '<')))
	})
	x.kwdict.set('album', album)

	params.set('pathname', '/album/' + album.get('id').str())
	x.pagination(page, x.root + '/json', params, emit)!
}

struct ImgbbImage {
	Imgbb
}

fn (mut x ImgbbImage) items() ! {
	image_items(mut x)!
}

fn (mut x ImgbbImage) posts(emit Emit) ! {
	url := '${x.root}/${x.group(0)}'
	page := x.request(url)!.text()
	mut extr := text.extract_from(page)

	image := value.dict({
		'id':     v(extr.get('property="og:url" content="https://ibb.co/', '"'))
		'title':  v(text.unescape(extr.get('"og:title" content="', ' hosted at ImgBB"')))
		'url':    v(extr.get('"og:image" content="', '"'))
		'width':  v(text.parse_int(extr.get('"og:image:width" content="', '"')))
		'height': v(text.parse_int(extr.get('"og:image:height" content="', '"')))
		'album':  v(extr.get('Added to <a', '</a>'))
		'date':   v(dt.parse_iso(extr.get('<span title="', '"')))
		'user':   util.json_loads(extr.get('CHV.obj.resource=', '};') + '}')!.get('user')
	})

	album := image.get('album').str()
	if album != '' {
		image.set('album', v({
			'id':    text.extr(album, '/album/', '"')
			'title': text.unescape(album.all_after_last('>'))
		}))
	} else {
		image.set('album', value.none_)
	}

	emit(image)!
}

struct ImgbbUser {
	Imgbb
}

fn (mut x ImgbbUser) items() ! {
	image_items(mut x)!
}

fn (mut x ImgbbUser) posts(emit Emit) ! {
	user, qs := x.group(0), x.group(1)
	url := 'https://${user}.imgbb.com/'
	params := text.parse_query(qs)
	response := x.request(url, params: params, allow_redirects: false)!

	if response.status < 300 {
		params.set('pathname', '/')
		x.pagination(response.text(), url + 'json', params, emit)!
		return
	}

	if response.status == 301 {
		return exception.not_found('user')
	}
	redirect := 'HTTP redirect to ' + response.headers.get_or('Location', '')
	if response.status == 302 {
		return exception.auth_required(['username & password', 'authenticated cookies'],
			resource: 'profile'
			message:  redirect
		)
	}
	return exception.abort(redirect)
}
