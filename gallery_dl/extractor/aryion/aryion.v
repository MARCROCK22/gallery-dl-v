// Copyright 2020-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://aryion.com/
module aryion

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { DateTime, Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?aryion\.com/g4'

// site is what the classes have in common.
const site = Class{
	category:       'aryion'
	filename_fmt:   '{id} {title}.{extension}'
	root:           'https://aryion.com'
	cookies_domain: '.aryion.com'
}

pub const classes = [
	Class{
		...site
		name:             'AryionGalleryExtractor'
		subcategory:      'gallery'
		categorytransfer: true
		directory_fmt:    ['{category}', '{user!l}', '{path:I}']
		archive_fmt:      '{id}'
		pattern:          base_pattern + r'/(?:gallery/|user/|latest.php\?name=)([^/?#]+)'
		example:          'https://aryion.com/g4/gallery/USER'
		new:              fn () Site {
			return &AryionGallery{}
		}
	},
	Class{
		...site
		name:          'AryionFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{user!l}', 'favorites', '{folder}']
		archive_fmt:   'f_{user}_{id}'
		pattern:       base_pattern + '/favorites/([^/?#]+)(?:/([^?#]+))?'
		example:       'https://aryion.com/g4/favorites/USER'
		new:           fn () Site {
			return &AryionFavorite{}
		}
	},
	Class{
		...site
		name:          'AryionMessagepageExtractor'
		subcategory:   'messagepage'
		directory_fmt: ['{category}', '{user!l}']
		archive_fmt:   '{id}'
		pattern:       base_pattern + r'/messagepage\.php()'
		example:       'https://aryion.com/g4/messagepage.php'
		new:           fn () Site {
			return &AryionMessagepage{}
		}
	},
	Class{
		...site
		name:          'AryionTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', 'tags', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/tags\.php\?([^#]+)'
		example:       'https://aryion.com/g4/tags.php?tag=TAG'
		new:           fn () Site {
			return &AryionTag{}
		}
	},
	Class{
		...site
		name:          'AryionSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'searches',
			'{search[prefix]}{search[q]|search[tags]|search[user]}']
		archive_fmt:   's_{search[prefix]}{search[q]|search[tags]|search[user]}_{id}'
		pattern:       base_pattern + r'/search\.php\?([^#]+)'
		example:       'https://aryion.com/g4/search.php?q=TEXT&tags=TAGS&user=USER'
		new:           fn () Site {
			return &AryionSearch{}
		}
	},
	Class{
		...site
		name:          'AryionPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{user!l}', '{path:I}']
		archive_fmt:   '{id}'
		pattern:       base_pattern + r'/view/(\d+)'
		example:       'https://aryion.com/g4/view/12345'
		new:           fn () Site {
			return &AryionPost{}
		}
	},
	Class{
		...site
		name:          'AryionWatchExtractor'
		subcategory:   'watch'
		directory_fmt: ['{category}', '{user!l}']
		archive_fmt:   '{id}'
		pattern:       base_pattern + r'/watch\.php\?id=([^&#]+)'
		example:       'https://aryion.com/g4/watch.php?id=USER'
		new:           fn () Site {
			return &AryionWatch{}
		}
	},
]

const cookies_names = ['phpbb3_rl7a3_sid']

struct Aryion {
	extractor.Extractor
mut:
	user      string
	recursive bool = true
	data      Value // what every post gets
}

// AryionSite is a site whose items() is post_items().
interface AryionSite {
	Site
mut:
	aryion() &Aryion
	// posts emits relevant post IDs.
	posts(emit Emit) !
	// metadata returns general metadata.
	metadata() !Value
}

fn (mut x Aryion) aryion() &Aryion {
	return unsafe { &x }
}

fn (mut x Aryion) setup() ! {
	x.user = x.group(0)
}

fn (mut x Aryion) login() ! {
	if x.cookies_check(cookies_names) {
		return
	}

	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('aryion._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		},
			exp: 14 * 86400
			mem: false
		)!)
	}
}

fn (mut x Aryion) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	url := x.root + '/forum/ucp.php?mode=login'
	data := value.dict({
		'username': v(username)
		'password': v(password)
		'login':    v('Login')
	})

	response := x.request(url, method: 'POST', data: data)!
	if !response.content()!.bytestr().contains('You have been successfully logged in.') {
		err := text.extr(response.text(), '<div class="error">', '<')
		return if err != '' {
			exception.authentication("'${text.unescape(err)}'")
		} else {
			exception.authentication()
		}
	}
	cookies := new_dict()
	for name in cookies_names {
		cookies.set(name, response.cookies.get(name) or {
			return value.new_error('KeyError', value.str_repr("name='${name}', domain=None, path=None"))
		})
	}
	return cookies
}

// post_items is AryionExtractor.items().
fn post_items(mut s AryionSite) ! {
	mut x := s.aryion()
	x.login()!
	x.data = s.metadata()!

	s.posts(fn [mut x] (id Value) ! {
		post_id := id.str()
		post := x.parse_post(post_id)!
		if post.truthy() {
			if x.data.truthy() {
				post.update(x.data)
			}
			x.yield_directory(post)!
			x.yield_url(post.at('url')!.str(), post)!
		} else if post.is_bool() && x.recursive {
			base := x.root + '/g4/view/'
			// upstream uses the same variable as for the metadata: all following posts get this
			data := value.dict({
				'_extractor': v('AryionPostExtractor')
			})
			x.data = data
			x.pagination_params(base + post_id, value.none_, '', "'", fn [mut x, base, data] (id Value) ! {
				x.yield_queue(base + id.str(), data)!
			})!
		}
	})!
}

fn (mut x Aryion) metadata() !Value {
	return value.none_
}

// pagination_params emits the IDs between `needle` and `quote`; '' is the needle for gallery items.
fn (mut x Aryion) pagination_params(url string, params_ Value, needle_ string, quote string, emit Emit) ! {
	params := if params_.is_none() { new_dict() } else { params_ }
	mut num := text.parse_int(params.get('p'), 1)
	params.set('p', num)

	needle := if needle_ == '' { "class='gallery-item' id=" + quote } else { needle_ }

	for {
		page := x.request(url, params: params)!.text()

		ids := text.extract_iter(page, needle, quote)
		for post_id in ids {
			emit(v(post_id))!
		}

		if ids.len < 40 && !page.contains('>Next &gt;&gt;<') {
			return
		}
		num++
		params.set('p', num)
	}
}

fn (mut x Aryion) pagination_next(url_ string, emit Emit) ! {
	mut url := url_
	for {
		page := x.request(url)!.text()
		for post_id in text.extract_iter(page, "thumb' href='/g4/view/", "'") {
			emit(v(post_id))!
		}

		pos := page.index('Next &gt;&gt;') or { return }
		url = x.root + text.unescape(text.rextr(page, "href='", "'", pos: pos))
	}
}

// pagination_folders emits the posts of a folder, '' for all, and those of the folders in it that are
// not in the set `seen`.
fn (mut x Aryion) pagination_folders(url_ string, folder_ string, seen Value, emit Emit) ! {
	mut url := url_
	if folder_ == '' {
		x.kwdict.set('folder', '')
	} else {
		url = '${url}/${folder_}'
		folder := text.unquote(folder_)
		x.kwdict.set('folder', folder)
		x.log.debug("Descending into folder '${folder}'")
	}

	mut num := 1
	params := value.dict({
		'p': v(num)
	})
	for {
		page := x.request(url, params: params)!.text()

		items := text.extract_iter(page, "<li class='gallery-item", '</li>')
		for item in items {
			if text.extr(item, 'data-item-type="', '"') == 'Folders' {
				_, _, folder := text.rpartition(text.extr(item, "href='", "'"), '/')
				if !seen.contains(folder) {
					seen.add(v(folder))!
					if x.recursive {
						x.pagination_folders(url, folder, seen, emit)!
					} else {
						x.log.debug("Skipping folder '${folder}'")
					}
				}
			} else {
				emit(v(text.extr(item, "data-item-id='", "'")))!
			}
		}

		if items.len < 40 && !page.contains('>Next &gt;&gt;<') {
			break
		}
		num++
		params.set('p', num)
	}

	x.kwdict.set('folder', '')
}

// pagination_users emits the paths of users.
fn (mut x Aryion) pagination_users(url string, params Value, emit Emit) ! {
	mut num := 1
	for {
		page := x.request(url, params: params)!.text()
		// upstream searches from the last character on when there is no gallery
		pos := page.index("id='gallery-items'") or { -1 }

		for path in text.extract_iter(page, "class='user-link' href='", "'", pos) {
			emit(v(path))!
		}

		if !page.contains('>Next &gt;&gt;<') {
			break
		}
		num++
		params.set('p', num)
	}
}

// parse_post returns the metadata of a post, False for a folder, and None after an error.
fn (mut x Aryion) parse_post(post_id string) !Value {
	url := '${x.root}/g4/data.php?id=${post_id}'
	response := x.request(url, method: 'HEAD', fatal: .no, allow_redirects: false)!

	if response.status >= 400 {
		x.log.warning("Unable to fetch post ${post_id} ('${response.status} ${response.reason}')")
		return value.none_
	}
	if response.status >= 300 {
		// folder
		return v(false)
	}

	headers := response.headers

	// get filename from 'Content-Disposition' header
	mut fname, _, mut ext := text.rpartition(text.filename_from_contentdisposition(headers.get_or('content-disposition',
		'')), '.')
	if fname == '' {
		fname, ext = ext, fname
	}

	// get file size from 'Content-Length' header
	clen := headers.get_or('content-length', '')

	// fix 'Last-Modified' header
	mut lmod := headers.get('last-modified') or {
		return value.new_error('KeyError', "'last-modified'")
	}
	if lmod.len < 23 {
		return value.new_error('IndexError', 'string index out of range')
	}
	if lmod[22] != `:` {
		lmod = '${lmod[..22]}:${value.slice(lmod, 22, 24)} GMT'
	}
	response.close()

	post_url := '${x.root}/g4/view/${post_id}'
	mut extr := text.extract_from(x.request(post_url)!.text())

	title, _, artist := text.rpartition(text.unescape(extr.get('<title>g4 :: ', '<')), ' by ')

	post := new_dict()
	post.set('id', text.parse_int(post_id))
	post.set('url', url)
	post.set('user', if x.user != '' { x.user } else { artist })
	post.set('title', text.unescape(title))
	post.set('artist', artist)
	post.set('description', text.unescape(extr.get('property="og:description" content="', '"')))
	crumbs := text.split_html(extr.get("cookiecrumb'>", '</span'))
	mut path := []string{}
	for i := 4; i < crumbs.len - 1; i += 2 {
		path << crumbs[i]
	}
	post.set('path', path)
	date := dt.parsedate(lmod) or {
		return value.new_error('TypeError', "'NoneType' object is not subscriptable")
	}
	post.set('date', DateTime{
		...date
		offset: none
	})
	mut uploaded := extr.get('<b>Uploaded</b>:', '<')
	if uploaded != '' {
		uploaded = extr.get("title='", "'").replace('1st', '1th').replace('2nd', '2th').replace('3rd',
			'3th')
	}
	post.set('date_uploaded', dt.parse(uploaded, '%b %dth, %Y %I:%M %p').add(dt.timedelta(
		seconds: 18000
	))!)
	post.set('size', text.parse_int(clen))
	post.set('views', text.parse_int(extr.get('Views</b>:', '<').replace(',', '')))
	post.set('width', text.parse_int(extr.get('Resolution</b>:', 'x')))
	post.set('height', text.parse_int(extr.get('', '<')))
	post.set('favorites', text.parse_int(extr.get('Favorites</b>:', '<')))
	post.set('comments', text.parse_int(extr.get('Comments</b>:', '<')))
	post.set('tags', text.split_html(extr.get("class='taglist'>", '</span>')))
	post.set('filename', fname)
	post.set('extension', ext)
	post.set('_http_lastmodified', lmod)
	return post
}

// AryionGallery is for a user's gallery on eka's portal.
struct AryionGallery {
	Aryion
mut:
	offset int
}

fn (mut x AryionGallery) init() ! {
	x.offset = 0
	x.recursive = x.config('recursive', v(true)).truthy()
}

fn (mut x AryionGallery) skip_files(num int) !int {
	if x.recursive {
		return 0
	}
	x.offset += num
	return num
}

fn (mut x AryionGallery) items() ! {
	post_items(mut x)!
}

fn (mut x AryionGallery) posts(emit Emit) ! {
	if x.recursive {
		url := '${x.root}/g4/gallery/${x.user}'
		x.pagination_params(url, value.none_, '', "'", emit)!
	} else {
		url := '${x.root}/g4/latest.php?name=${x.user}'
		x.pagination_next(url, fn [mut x, emit] (post_id Value) ! {
			if x.offset > 0 {
				x.offset--
				return
			}
			emit(post_id)!
		})!
	}
}

// AryionFavorite is for a user's favorites gallery.
struct AryionFavorite {
	Aryion
}

fn (mut x AryionFavorite) init() ! {
	x.recursive = x.config('recursive', v(true)).truthy()
}

fn (mut x AryionFavorite) items() ! {
	post_items(mut x)!
}

fn (mut x AryionFavorite) posts(emit Emit) ! {
	url := '${x.root}/g4/favorites/${x.user}'
	x.pagination_folders(url, x.group(1), value.new_set([])!, emit)!
}

// AryionMessagepage is for submissions by watched users and tags.
struct AryionMessagepage {
	Aryion
}

fn (mut x AryionMessagepage) items() ! {
	post_items(mut x)!
}

fn (mut x AryionMessagepage) posts(emit Emit) ! {
	if !x.cookies_check(cookies_names) {
		return exception.auth_required(['username & password', 'authenticated cookies'],
			resource: 'watched Submissions'
		)
	}
	x.cookies.set('g4p_msgpage_style', 'plain', 'aryion.com')
	url := x.root + '/g4/messagepage.php'
	x.pagination_params(url, value.none_, 'data-item-id="', '"', emit)!
}

// AryionTag is for tag searches on eka's portal.
struct AryionTag {
	Aryion
mut:
	params Value
}

fn (mut x AryionTag) init() ! {
	x.params = text.parse_query(x.user)
	x.user = ''
}

fn (mut x AryionTag) items() ! {
	post_items(mut x)!
}

fn (mut x AryionTag) metadata() !Value {
	return value.dict({
		'search_tags': x.params.get('tag')
	})
}

fn (mut x AryionTag) posts(emit Emit) ! {
	url := x.root + '/g4/tags.php'
	x.pagination_params(url, x.params, '', "'", emit)!
}

// AryionSearch is for searches on eka's portal.
struct AryionSearch {
	Aryion
}

fn (mut x AryionSearch) items() ! {
	post_items(mut x)!
}

fn (mut x AryionSearch) metadata() !Value {
	params := text.parse_query(x.user)
	params.set('prefix', if params.get('q').truthy() {
		''
	} else if params.get('tags').truthy() {
		't_'
	} else if params.get('user').truthy() {
		'u_'
	} else {
		''
	})
	return value.dict({
		'search': params
	})
}

fn (mut x AryionSearch) posts(emit Emit) ! {
	url := '${x.root}/g4/search.php?${x.user}'
	x.pagination_next(url, emit)!
}

// AryionPost is for individual posts on eka's portal.
struct AryionPost {
	Aryion
}

fn (mut x AryionPost) items() ! {
	post_items(mut x)!
}

fn (mut x AryionPost) posts(emit Emit) ! {
	post_id := x.user
	x.user = ''
	emit(v(post_id))!
}

// AryionWatch is for watched users.
struct AryionWatch {
	Aryion
}

fn (mut x AryionWatch) items() ! {
	data := value.dict({
		'_extractor': v('AryionGalleryExtractor')
	})

	url := x.root + '/g4/watch.php'
	params := value.dict({
		'id': v(x.user)
		'p':  v(1)
	})
	x.pagination_users(url, params, fn [mut x, data] (path Value) ! {
		x.yield_queue(x.root + path.s, data)!
	})!
}
