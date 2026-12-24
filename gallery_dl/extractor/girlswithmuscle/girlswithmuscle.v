// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

module girlswithmuscle

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?girlswithmuscle\.com'

// site is what the classes have in common.
const site = Class{
	category:      'girlswithmuscle'
	directory_fmt: ['{category}', '{model}']
	filename_fmt:  '{model}_{id}.{extension}'
	archive_fmt:   '{type}_{model}_{id}'
	root:          'https://www.girlswithmuscle.com'
}

pub const classes = [
	Class{
		...site
		name:        'GirlswithmusclePostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(\d+)'
		example:     'https://www.girlswithmuscle.com/12345/'
		new:         fn () Site {
			return &Post{}
		}
	},
	Class{
		...site
		name:        'GirlswithmuscleSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + '/images/(.*)'
		example:     'https://www.girlswithmuscle.com/images/?name=MODEL'
		new:         fn () Site {
			return &Search{}
		}
	},
]

const anubis_title = '<title>Making sure you&#39;re not a bot!</title>'

const page_numbers = re.re(r'Page (\d+) of (\d+)')

// Girlswithmuscle is the base of all extractors.
struct Girlswithmuscle {
	extractor.Extractor
}

fn (mut x Girlswithmuscle) init() ! {
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		mut response := x.base_request(url, a)!

		// `content.find(title, 0, 100) > 0`: all of it is in the first 100 bytes, but not at the start
		content := response.content()!
		start := content[..int_min(content.len, 100)].bytestr()
		pos := start.index(anubis_title) or { 0 }
		if pos > 0 {
			x.log.info("Visit '${url}' in a browser and pass its extracted cookies to bypass the Anubis challenge")
			return exception.challenge('Anubis challenge', response)
		}

		return response
	}
}

fn (mut x Girlswithmuscle) login() ! {
	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('girlswithmuscle._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		},
			exp: 14 * 86400
			mem: false
		)!)
	}
}

fn (mut x Girlswithmuscle) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	url := x.root + '/login/'
	mut page := x.request(url)!.text()
	csrf_token := text.extr(page, 'name="csrfmiddlewaretoken" value="', '"')

	headers := {
		'Origin':  x.root
		'Referer': url
	}
	data := value.dict({
		'csrfmiddlewaretoken': v(csrf_token)
		'username':            v(username)
		'password':            v(password)
		'next':                v('/')
	})
	response := x.request(url, method: 'POST', headers: headers, data: data)!

	if response.history.len == 0 {
		return exception.authentication()
	}

	page = response.text()
	if page.contains('>Wrong username or password') {
		return exception.authentication()
	}
	if page.contains('>Log in<') {
		return exception.authentication('Account data is missing')
	}

	return extractor.cookie_dict(response.history[0].cookies)
}

// Post is for individual posts on girlswithmuscle.com
struct Post {
	Girlswithmuscle
}

fn (mut x Post) items() ! {
	x.login()!

	page := x.request('${x.root}/${x.group(0)}/')!.text()
	if page == '' {
		return exception.not_found('post')
	}

	metadata := x.metadata(page)

	mut url := text.extr(page, 'class="main-image" src="', '"')
	if url != '' {
		metadata.set('type', 'picture')
	} else {
		url = text.extr(page, '<source src="', '"')
		metadata.set('type', 'video')
	}

	text.nameext_from_url(url, metadata)
	x.yield_directory(metadata)!
	x.yield_url(url, metadata)!
}

fn (x &Post) metadata(page string) Value {
	source := text.remove_html(text.extr(page, '<div id="info-source" style="display: none">',
		'</div>'))
	image_info := text.extr(page, '<div class="image-info">', '</div>')
	uploader := text.remove_html(text.extr(image_info, '<span class="username-html">', '</a>'))

	tags := text.extr(page, 'id="tags-text">', '</div>')
	score := text.parse_int(text.remove_html(text.extr(page, 'Score: <b>', '</span')))
	model := extract_model(page)

	mut tag_list := []string{}
	for i, tag in text.split_html(tags) {
		if i % 2 == 1 {
			tag_list << tag
		}
	}

	data := new_dict()
	data.set('id', x.group(0))
	data.set('model', model)
	data.set('model_list', parse_model_list(model))
	data.set('tags', tag_list)
	data.set('date', dt.parse_iso(value.slice(text.extr(page, 'class="hover-time"  title="', '"'),
		0, 19)))
	data.set('is_favorite', parse_is_favorite(page))
	data.set('source_filename', source)
	data.set('uploader', uploader)
	data.set('score', score)
	data.set('comments', extract_comments(page))
	return data
}

fn extract_model(page string) string {
	model := text.extr(page, '<title>', '</title>')
	return if model.starts_with('Picture #') { 'unknown' } else { model }
}

fn parse_model_list(model string) []string {
	if model == 'unknown' {
		return []
	}
	return model.split(',').map(text.strip(it))
}

fn parse_is_favorite(page string) Value {
	fav_button := text.extr(page, 'id="favorite-button">', '</span>')
	unfav_button := text.extr(page, 'class="actionbutton unfavorite-button">', '</span>')

	mut is_favorite := value.none_
	if unfav_button == 'Unfavorite' {
		is_favorite = v(true)
	}
	if fav_button == 'Favorite' {
		is_favorite = v(false)
	}

	return is_favorite
}

fn extract_comments(page string) []string {
	return text.extract_iter(page, '<div class="comment-body-inner">', '</div>').map(text.strip(it))
}

// Search is for search results on girlswithmuscle.com
struct Search {
	Girlswithmuscle
}

fn (mut x Search) pages(emit fn (string) !) ! {
	query := x.group(0)
	response := x.request('${x.root}/images/${query}')!
	if response.history.len > 0 {
		return exception.authorization('Request was redirected to "${response.url}", try logging in')
	}
	page := response.text()

	m := page_numbers.search(page) or {
		return value.new_error('AttributeError', "'NoneType' object has no attribute 'groups'")
	}
	current, total := text.parse_int(m.group(1)), text.parse_int(m.group(2))

	emit(page)!
	for i in current + 1 .. total + 1 {
		emit(x.request('${x.root}/images/${i}/${query}')!.text())!
	}
}

fn (mut x Search) items() ! {
	x.login()!
	x.pages(fn [mut x] (page string) ! {
		data := value.dict({
			'_extractor':   v('GirlswithmusclePostExtractor')
			'gallery_name': v(text.unescape(text.extr(page, '<title>', '<')))
		})
		for imgid in text.extract_iter(page, 'id="imgid-', '"') {
			x.yield_queue('${x.root}/${imgid}/', data)!
		}
	})!
}
