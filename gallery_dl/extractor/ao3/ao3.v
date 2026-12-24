// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://archiveofourown.org/
module ao3

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?a(?:rchiveofourown|o3)\.(?:org|com|net)'

// site is what the classes have in common.
const site = Class{
	category:         'ao3'
	categorytransfer: true
	root:             'https://archiveofourown.org'
	cookies_domain:   '.archiveofourown.org'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'Ao3WorkExtractor'
		subcategory:   'work'
		directory_fmt: ['{category}', '{author}']
		filename_fmt:  '{id} {title}.{extension}'
		archive_fmt:   '{id}.{extension}'
		pattern:       base_pattern + r'/works/(\d+)'
		example:       'https://archiveofourown.org/works/12345'
		new:           fn () Site {
			return &Ao3Work{}
		}
	},
	Class{
		...site
		name:        'Ao3SeriesExtractor'
		subcategory: 'series'
		pattern:     base_pattern + r'(/series/(\d+))'
		example:     'https://archiveofourown.org/series/12345'
		new:         fn () Site {
			return &Ao3Works{}
		}
	},
	Class{
		...site
		name:        'Ao3TagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'(/tags/([^/?#]+)/works(?:/?\?.+)?)'
		example:     'https://archiveofourown.org/tags/TAG/works'
		new:         fn () Site {
			return &Ao3Works{}
		}
	},
	Class{
		...site
		name:        'Ao3SearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'(/works/search/?\?.+)'
		example:     'https://archiveofourown.org/works/search?work_search[query]=air'
		new:         fn () Site {
			return &Ao3Works{}
		}
	},
	Class{
		...site
		name:           'Ao3UserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + r'/users/([^/?#]+(?:/pseuds/[^/?#]+)?)(?:/profile)?/?(?:$|\?|#)'
		example:        'https://archiveofourown.org/users/USER'
		new:            fn () Site {
			return &Ao3User{}
		}
	},
	Class{
		...site
		name:        'Ao3UserWorksExtractor'
		subcategory: 'user-works'
		pattern:     base_pattern + r'(/users/([^/?#]+)/(?:pseuds/([^/?#]+)/)?works(?:/?\?.+)?)'
		example:     'https://archiveofourown.org/users/USER/works'
		new:         fn () Site {
			return &Ao3Works{}
		}
	},
	Class{
		...site
		name:        'Ao3UserSeriesExtractor'
		subcategory: 'user-series'
		pattern:     base_pattern + r'(/users/([^/?#]+)/(?:pseuds/([^/?#]+)/)?series(?:/?\?.+)?)'
		example:     'https://archiveofourown.org/users/USER/series'
		new:         fn () Site {
			return &Ao3UserSeries{}
		}
	},
	Class{
		...site
		name:        'Ao3UserBookmarkExtractor'
		subcategory: 'user-bookmark'
		pattern:     base_pattern + r'(/users/([^/?#]+)/(?:pseuds/([^/?#]+)/)?bookmarks(?:/?\?.+)?)'
		example:     'https://archiveofourown.org/users/USER/bookmarks'
		new:         fn () Site {
			return &Ao3UserBookmark{}
		}
	},
	Class{
		...site
		name:        'Ao3SubscriptionsExtractor'
		subcategory: 'subscriptions'
		pattern:     base_pattern + r'(/users/([^/?#]+)/subscriptions(?:/?\?.+)?)'
		example:     'https://archiveofourown.org/users/USER/subscriptions'
		new:         fn () Site {
			return &Ao3Subscriptions{}
		}
	},
]

const cookies_names = ['remember_user_token']

// Ao3 is the base of all extractors.
struct Ao3 {
	extractor.Extractor
}

// Ao3Works is for the works of a series, a tag, a search or a user.
struct Ao3Works {
	Ao3
}

fn (mut x Ao3Works) items() ! {
	x.login()!

	base := x.root + '/works/'
	data := value.dict({
		'_extractor': v('Ao3WorkExtractor')
		'type':       v('work')
	})

	x.works(fn [mut x, base, data] (work_id Value) ! {
		x.yield_queue(base + work_id.str(), data)!
	})!
}

// items_list sends the works, series and users of a list.
fn (mut x Ao3) items_list(type_ string, find fn (string) []string, part bool) ! {
	x.login()!

	base := x.root + '/'
	data_work := value.dict({
		'_extractor': v('Ao3WorkExtractor')
		'type':       v('work')
	})
	data_series := value.dict({
		'_extractor': v('Ao3SeriesExtractor')
		'type':       v('series')
	})
	data_user := value.dict({
		'_extractor': v('Ao3UserExtractor')
		'type':       v('user')
	})

	x.pagination(x.group(0), find, fn [mut x, type_, part, base, data_work, data_series, data_user] (e Value) ! {
		item := e.str()
		mut path := item
		if part {
			// without a slash, this is all but the last character
			path = if end := item.last_index('/') { item[..end] } else { value.slice(item, 0, -1) }
		}
		url := base + path
		if item.starts_with('works/') {
			x.yield_queue(url, data_work)!
		} else if item.starts_with('series/') {
			x.yield_queue(url, data_series)!
		} else if item.starts_with('users/') {
			x.yield_queue(url, data_user)!
		} else {
			x.log.warning("Unsupported ${type_} type '${path}'")
		}
	})!
}

fn (mut x Ao3) works(emit Emit) ! {
	x.pagination(x.group(0), needle('<li id="work_'), emit)!
}

fn (mut x Ao3) login() ! {
	if x.cookies_check(cookies_names) {
		return
	}

	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('ao3._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		},
			exp: 90 * 86400
			mem: false
		)!)
	}
}

fn (mut x Ao3) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	url := x.root + '/users/login'
	page := x.request(url)!.text()

	pos := page.index('id="loginform"') or { -1 }
	token, end := text.extract(page, ' name="authenticity_token" value="', '"', pos)
	if token == '' {
		x.log.error("Unable to extract 'authenticity_token'")
	}
	if end == pos {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}

	data := value.dict({
		'authenticity_token': v(text.unescape(token))
		'user[login]':        v(username)
		'user[password]':     v(password)
		'user[remember_me]':  v('1')
		'commit':             v('Log In')
	})

	response := x.request(url, method: 'POST', data: data)!
	if response.history.len == 0 {
		return exception.authentication()
	}

	remember := response.history[0].cookies.get('remember_user_token') or {
		return exception.authentication()
	}

	return value.dict({
		'remember_user_token': v(remember)
		'user_credentials':    v('1')
	})
}

// needle finds everything between a text and the next quote.
fn needle(begin string) fn (string) []string {
	return fn [begin] (page string) []string {
		return text.extract_iter(page, begin, '"')
	}
}

fn (mut x Ao3) pagination(path_ string, find fn (string) []string, emit Emit) ! {
	mut path := path_
	for {
		page := x.request(x.root + path)!.text()

		for item in find(page) {
			emit(v(item))!
		}

		path = text.extr(page, '<a rel="next" href="', '"')
		if path == '' {
			path = text.extr(page, '<li class="next"><a href="', '"')
		}
		if path == '' {
			return
		}
		path = text.unescape(path)
	}
}

// Ao3Work is for an AO3 work.
struct Ao3Work {
	Ao3
mut:
	formats Value
}

fn (mut x Ao3Work) init() ! {
	formats := x.config('formats')
	x.formats = if formats.is_none() {
		v(['pdf'])
	} else if !formats.truthy() {
		value.new_list()
	} else if formats.is_str() {
		v(text.lower(formats.s).replace(' ', '').split(','))
	} else {
		formats
	}

	x.cookies.set('view_adult', 'true', 'archiveofourown.org')
}

fn (mut x Ao3Work) items() ! {
	x.login()!

	work_id := x.group(0)
	response := x.request('${x.root}/works/${work_id}', notfound: x.cls.subcategory)!

	if response.url.ends_with('/users/login?restricted=true') {
		return exception.authorization('Login required to access member-only works')
	}
	page := response.text()
	if page.len_utf8() < 20000
		&& page.contains('<h2 class="landmark heading">Adult Content Warning</') {
		return exception.abort('Adult Content')
	}

	mut extr := text.extract_from(page)

	chapters := new_dict()
	cindex := extr.get(' id="chapter_index"', '</ul>')
	for ch in text.extract_iter(cindex, ' value="', '</option>') {
		cid, _, cname := text.partition(ch, '">')
		chapters.set(cid, text.unescape(cname))
	}

	mut fmts := map[string]string{}
	mut path := ''
	download := extr.get(' class="download"', '</ul>')
	for dl in text.extract_iter(download, ' href="', '</') {
		href, _, type_ := text.rpartition(dl, '">')
		path = href
		fmts[text.lower(type_)] = path
	}
	_, _, updated_at := text.rpartition(path, 'updated_at=')

	data := new_dict()
	data.set('id', text.parse_int(work_id))
	data.set('rating', text.split_html(extr.get('<dd class="rating tags">', '</dd>')))
	data.set('warnings', text.split_html(extr.get('<dd class="warning tags">', '</dd>')))
	data.set('categories', text.split_html(extr.get('<dd class="category tags">', '</dd>')))
	data.set('fandom', text.split_html(extr.get('<dd class="fandom tags">', '</dd>')))
	data.set('relationships', text.split_html(extr.get('<dd class="relationship tags">', '</dd>')))
	data.set('characters', text.split_html(extr.get('<dd class="character tags">', '</dd>')))
	data.set('tags', text.split_html(extr.get('<dd class="freeform tags">', '</dd>')))
	lang := extr.get('<dd class="language" lang="', '"')
	data.set('lang', lang)
	series := extr.get('<dd class="series">', '</dd>')
	data.set('series', series)
	data.set('date', dt.parse_iso(extr.get('<dd class="published">', '<')))
	data.set('date_completed', dt.parse_iso(extr.get('>Completed:</dt><dd class="status">',
		'<')))
	data.set('date_updated', dt.parse_ts(updated_at))
	data.set('words', parse_count(extr.get('<dd class="words">', '<')))
	data.set('chapters', chapters)
	data.set('comments', parse_count(extr.get('<dd class="comments">', '<')))
	data.set('likes', parse_count(extr.get('<dd class="kudos">', '<')))
	data.set('bookmarks', parse_count(text.remove_html(extr.get('<dd class="bookmarks">', '</dd>'))))
	data.set('views', parse_count(extr.get('<dd class="hits">', '<')))
	data.set('title', text.unescape(text.remove_html(extr.get(' class="title heading">', '</h2>'))))
	data.set('author', text.unescape(text.remove_html(extr.get(' class="byline heading">',
		'</h3>'))))
	data.set('summary', text.split_html(extr.get(' class="heading">Summary:</h3>', '</div>')))
	language := util.code_to_language(lang)
	data.set('language', if language == '' { value.none_ } else { v(language) })

	if series != '' {
		extr = text.extract_from(series)
		info := new_dict()
		info.set('prev', extr.get(' class="previous" href="/works/', '"'))
		info.set('index', extr.get(' class="position">Part ', ' '))
		info.set('id', extr.get(' href="/series/', '"'))
		info.set('name', text.unescape(extr.get('>', '<')))
		info.set('next', extr.get(' class="next" href="/works/', '"'))
		data.set('series', info)
	} else {
		data.set('series', value.none_)
	}

	x.yield_directory(data)!
	for fmt in x.formats.iter()! {
		file := fmts[fmt.str()] or {
			x.log.warning("${work_id}: Format '${fmt}' not available")
			continue
		}
		url := text.urljoin(x.root, file)
		x.yield_url(url, text.nameext_from_url(url, data))!
	}
}

fn parse_count(num string) i64 {
	return text.parse_int(num.replace(',', ''))
}

// Ao3User is for an AO3 user profile.
struct Ao3User {
	Ao3
}

fn (mut x Ao3User) items() ! {
	base := '${x.root}/users/${x.group(0)}/'
	x.dispatch_extractors([
		['Ao3UserWorksExtractor', base + 'works'],
		['Ao3UserSeriesExtractor', base + 'series'],
		['Ao3UserBookmarkExtractor', base + 'bookmarks'],
	], default: ['user-works', 'user-series'])!
}

// Ao3UserSeries is for series of an AO3 user.
struct Ao3UserSeries {
	Ao3
}

fn (mut x Ao3UserSeries) items() ! {
	x.login()!

	base := x.root + '/series/'
	data := value.dict({
		'_extractor': v('Ao3SeriesExtractor')
	})

	x.series(fn [mut x, base, data] (series_id Value) ! {
		x.yield_queue(base + series_id.str(), data)!
	})!
}

fn (mut x Ao3UserSeries) series(emit Emit) ! {
	x.pagination(x.group(0), needle('<li id="series_'), emit)!
}

// Ao3UserBookmark is for bookmarked works of an AO3 user.
struct Ao3UserBookmark {
	Ao3
}

fn (mut x Ao3UserBookmark) items() ! {
	x.items_list('bookmark', needle('<span class="count"><a href="/'), true)!
}

// Ao3Subscriptions is for your AO3 account's subscriptions.
struct Ao3Subscriptions {
	Ao3
}

fn (mut x Ao3Subscriptions) items() ! {
	x.items_list('subscription', fn (page string) []string {
		return re.re(r'<dt>\s+<a href="/([^"]+)').findall(page)
	}, false)!
}
