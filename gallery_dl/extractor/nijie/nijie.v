// Copyright 2015-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for nijie instances
module nijie

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.value { DateTime, Emit, Value, dict, v }

const family = extractor.new_family('Nijie', [
	Instance{
		category: 'nijie'
		root:     'https://nijie.info'
		pattern:  r'(?:www\.)?nijie\.info'
	},
	Instance{
		category: 'horne'
		root:     'https://horne.red'
		pattern:  r'(?:www\.)?horne\.red'
	},
])

// site is what the classes have in common.
const site = Class{
	async_mode:       true
	basecategory:     'Nijie'
	directory_fmt:    ['{category}', '{user_id}']
	filename_fmt:     '{image_id}_p{num}.{extension}'
	archive_fmt:      '{image_id}_{num}'
	request_interval: '2.0-4.0'
	family:           family
}

pub const classes = [
	Class{
		...site
		name:        'NijieUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     r'/members\.php\?id=(\d+)'
		example:     'https://nijie.info/members.php?id=12345'
		new:         fn () Site {
			return &NijieUser{}
		}
	},
	Class{
		...site
		name:        'NijieIllustrationExtractor'
		subcategory: 'illustration'
		pattern:     r'/members_illust\.php\?id=(\d+)'
		example:     'https://nijie.info/members_illust.php?id=12345'
		new:         fn () Site {
			return &NijiePages{
				path: 'members_illust'
			}
		}
	},
	Class{
		...site
		name:        'NijieDoujinExtractor'
		subcategory: 'doujin'
		pattern:     r'/members_dojin\.php\?id=(\d+)'
		example:     'https://nijie.info/members_dojin.php?id=12345'
		new:         fn () Site {
			return &NijiePages{
				path: 'members_dojin'
			}
		}
	},
	Class{
		...site
		name:          'NijieFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'bookmarks', '{user_id}']
		archive_fmt:   'f_{user_id}_{image_id}_{num}'
		pattern:       r'/user_like_illust_view\.php\?id=(\d+)'
		example:       'https://nijie.info/user_like_illust_view.php?id=12345'
		new:           fn () Site {
			return &NijieFavorite{}
		}
	},
	Class{
		...site
		name:          'NijieNuitaExtractor'
		subcategory:   'nuita'
		directory_fmt: ['{category}', 'nuita', '{user_id}']
		archive_fmt:   'n_{user_id}_{image_id}_{num}'
		pattern:       r'/history_nuita\.php\?id=(\d+)'
		example:       'https://nijie.info/history_nuita.php?id=12345'
		new:           fn () Site {
			return &NijieNuita{}
		}
	},
	Class{
		...site
		name:        'NijieFeedExtractor'
		subcategory: 'feed'
		pattern:     r'/like_user_view\.php'
		example:     'https://nijie.info/like_user_view.php'
		new:         fn () Site {
			return &NijieFeed{}
		}
	},
	Class{
		...site
		name:        'NijieFollowedExtractor'
		subcategory: 'followed'
		pattern:     r'/like_my\.php'
		example:     'https://nijie.info/like_my.php'
		new:         fn () Site {
			return &NijieFollowed{}
		}
	},
	Class{
		...site
		name:        'NijieImageExtractor'
		subcategory: 'image'
		pattern:     r'/view(?:_popup)?\.php\?id=(\d+)'
		example:     'https://nijie.info/view.php?id=12345'
		new:         fn () Site {
			return &NijieImage{}
		}
	},
]

// Nijie is the base of the nijie extractors.
struct Nijie {
	extractor.Extractor
mut:
	user_id       i64
	user_name     Value
	cookies_names []string
}

// ImageSite is a site whose items() is image_items(). Nijie has all of its methods but base() and
// image_ids(): a site defines those that its upstream class does.
interface ImageSite {
	Site
mut:
	nijie() &Nijie
	// image_ids collects all relevant image-ids
	image_ids(emit Emit) !
	// extract_data extracts image metadata from 'page'
	extract_data(page string) !Value
}

fn (mut x Nijie) nijie() &Nijie {
	return unsafe { &x }
}

fn (mut x Nijie) setup() ! {
	x.user_id = text.parse_int(x.group(-1))
}

fn (mut x Nijie) initialize() ! {
	x.cookies_domain = '.' + x.root.all_after_last('/')
	x.cookies_names = [x.category + '_tok']
}

// image_items is NijieExtractor.items().
fn image_items(mut s ImageSite) ! {
	mut x := s.nijie()
	x.login()!

	s.image_ids(fn [mut s, mut x] (id Value) ! {
		image_id := id.str()
		url := '${x.root}/view.php?id=${image_id}'
		response := x.request(url, fatal: .no)!
		if response.status >= 400 {
			return
		}
		page := response.text()

		data := if x.category == 'horne' {
			extract_data_horne(page)!
		} else {
			s.extract_data(page)!
		}
		data.set('image_id', text.parse_int(image_id))

		if x.user_name.truthy() {
			data.set('user_id', x.user_id)
			data.set('user_name', x.user_name)
		} else {
			data.set('user_id', data.at('artist_id')!)
			data.set('user_name', data.at('artist_name')!)
		}

		urls := x.extract_images(image_id, page)!
		data.set('count', urls.len)

		x.yield_directory(data)!
		for num, src in urls {
			file := dict({
				'num': v(num)
				'url': v('https:' + src.to_str()!)
			})
			image := text.nameext_from_url(src.str(), file)
			image.update(data)
			if !image.at('extension')!.truthy() {
				image.set('extension', 'jpg')
			}
			x.yield_url(image.at('url')!.str(), image)!
		}
	})!
}

fn (mut x Nijie) extract_data(page string) !Value {
	mut extr := text.extract_from(page)
	keywords := text.unescape(extr.get('name="keywords" content="', '" />')).split(',')
	description := text.unescape(extr.get('"description": "', '"').replace('&amp;', '&'))
	date := japanese_time(dt.parse(extr.get('"datePublished": "', '"'), '%a %b %d %H:%M:%S %Y'))!
	return dict({
		'title':       v(text.strip(keywords[0]))
		'description': v(description)
		'date':        v(date)
		'artist_id':   v(text.parse_int(extr.get('/members.php?id=', '"')))
		'artist_name': v(keywords).idx(1)!
		'tags':        v(tags_of(keywords))
	})
}

// extract_data_horne extracts image metadata from 'page'
fn extract_data_horne(page string) !Value {
	mut extr := text.extract_from(page)
	keywords := text.unescape(extr.get('name="keywords" content="', '" />')).split(',')
	description := text.unescape(extr.get('property="og:description" content="', '"'))
	artist_id := text.parse_int(extr.get('members.php?id=', '"'))
	artist_name := v(keywords).idx(1)!
	_, _, date := text.rpartition(extr.get("itemprop='datePublished' content=", '<'), '>')
	return dict({
		'title':       v(text.strip(keywords[0]))
		'description': v(description)
		'artist_id':   v(artist_id)
		'artist_name': artist_name
		'tags':        v(tags_of(keywords))
		'date':        v(japanese_time(dt.parse_iso(date))!)
	})
}

// japanese_time converts a date from Japan to UTC.
fn japanese_time(date DateTime) !DateTime {
	return date.add(dt.timedelta(hours: -9))!
}

// tags_of is keywords[2:-1].
fn tags_of(keywords []string) []string {
	return if keywords.len > 3 { keywords[2..keywords.len - 1] } else { [] }
}

// extract_images are the URLs of the images of a post, or None for one that is not found.
fn (mut x Nijie) extract_images(image_id string, page string) ![]Value {
	if page.contains('&#diff_1" ') {
		// multiple images
		url := '${x.root}/view_popup.php?id=${image_id}'
		popup := x.request(url)!.text()
		mut urls := []Value{}
		for media in text.extract_iter(popup, 'href="javascript:void(0);"><', '>') {
			if media.contains(' src="') {
				urls << v(text.extr(media, ' src="', '"'))
			}
		}
		return urls
	}
	pos := (page.index('id="view-center"') or { -1 }) + 1
	return [text.extract_value(page[pos..], 'itemprop="image" src="', '"')]
}

fn extract_user_name(page string) string {
	return text.unescape(text.extr(page, '<br />', '<'))
}

fn (mut x Nijie) login() ! {
	if x.cookies_check(x.cookies_names) {
		return
	}

	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('nijie._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		}, exp: 90 * 86400, mem: false)!)
		return
	}

	return exception.authentication('Username and password required')
}

fn (mut x Nijie) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	url := x.root + '/login_int.php'
	data := dict({
		'email':    v(username)
		'password': v(password)
		'save':     v('on')
	})

	response := x.request(url, method: 'POST', data: data)!
	if response.text().contains('/login.php') {
		return exception.authentication()
	}
	return extractor.cookie_jar(x.cookies)
}

// pagination emits the image-ids of all pages. `user_name` is upstream's _extract_user_name().
fn (mut x Nijie) pagination(path string, user_name fn (string) string, emit Emit) ! {
	url := '${x.root}/${path}.php'
	mut p := 1
	params := dict({
		'id': v(x.user_id)
		'p':  v(p)
	})

	for {
		page := x.request(url, params: params, notfound: 'artist')!.text()

		if x.user_name.is_none() {
			x.user_name = v(user_name(page))
		}
		for illust_id in text.extract_iter(page, 'illust_id="', '"') {
			emit(v(illust_id))!
		}

		if !page.contains('<a rel="next"') {
			return
		}
		p++
		params.set('p', p)
	}
}

// NijieUser are nijie user profiles.
struct NijieUser {
	Nijie
}

fn (mut x NijieUser) items() ! {
	x.dispatch_extractors([
		['NijieIllustrationExtractor', x.user_url('members_illust')],
		['NijieDoujinExtractor', x.user_url('members_dojin')],
		['NijieFavoriteExtractor', x.user_url('user_like_illust_view')],
		['NijieNuitaExtractor', x.user_url('history_nuita')],
	], default: ['illustration', 'doujin'])!
}

fn (x &NijieUser) user_url(path string) string {
	return '${x.root}/${path}.php?id=${x.user_id}'
}

// NijiePages are all illustrations, or all doujin entries, of a nijie user.
struct NijiePages {
	Nijie
	path string
}

fn (mut x NijiePages) items() ! {
	image_items(mut x)!
}

fn (mut x NijiePages) image_ids(emit Emit) ! {
	x.pagination(x.path, extract_user_name, emit)!
}

// missing_self is the error of the _extract_data() of upstream's favorite and nuita extractors, which
// call that of their base class without `self`. They only work for horne, which does not use them.
fn missing_self() IError {
	return value.new_error('TypeError',
		"NijieExtractor._extract_data() missing 1 required positional argument: 'page'")
}

// NijieFavorite are all favorites/bookmarks of a nijie user.
struct NijieFavorite {
	Nijie
}

fn (mut x NijieFavorite) items() ! {
	image_items(mut x)!
}

fn (mut x NijieFavorite) image_ids(emit Emit) ! {
	x.pagination('user_like_illust_view', extract_user_name, emit)!
}

fn (mut x NijieFavorite) extract_data(page string) !Value {
	return missing_self()
}

// NijieNuita is a nijie user's 抜いた list.
struct NijieNuita {
	Nijie
}

fn (mut x NijieNuita) items() ! {
	image_items(mut x)!
}

fn (mut x NijieNuita) image_ids(emit Emit) ! {
	x.pagination('history_nuita', fn (page string) string {
		return text.unescape(text.extr(page, '<title>', 'さんの抜いた'))
	}, emit)!
}

fn (mut x NijieNuita) extract_data(page string) !Value {
	return missing_self()
}

// NijieFeed is the feed of the users that a nijie user likes.
struct NijieFeed {
	Nijie
}

fn (mut x NijieFeed) items() ! {
	image_items(mut x)!
}

fn (mut x NijieFeed) image_ids(emit Emit) ! {
	x.pagination('like_user_view', fn (page string) string {
		return ''
	}, emit)!
}

// NijieFollowed are followed nijie users.
struct NijieFollowed {
	Nijie
}

fn (mut x NijieFollowed) items() ! {
	x.login()!

	url := x.root + '/like_my.php'
	mut p := 1
	params := dict({
		'p': v(p)
	})
	data := dict({
		'_extractor': v('NijieUserExtractor')
	})

	for {
		page := x.request(url, params: params)!.text()

		for user_id in text.extract_iter(page, '"><a href="/members.php?id=', '"') {
			user_url := '${x.root}/members.php?id=${user_id}'
			x.yield_queue(user_url, data)!
		}

		if !page.contains('<a rel="next"') {
			return
		}
		p++
		params.set('p', p)
	}
}

// NijieImage is a nijie work/image.
struct NijieImage {
	Nijie
}

fn (mut x NijieImage) items() ! {
	image_items(mut x)!
}

fn (mut x NijieImage) image_ids(emit Emit) ! {
	emit(v(x.group(-1)))!
}
