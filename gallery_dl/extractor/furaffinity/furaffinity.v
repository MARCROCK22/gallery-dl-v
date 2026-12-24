// Copyright 2020-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.furaffinity.net/
module furaffinity

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.|sfw\.)?(?:f[ux]|f?xfu)raffinity\.net'

// site is what the classes have in common.
const site = Class{
	category:         'furaffinity'
	directory_fmt:    ['{category}', '{user!l}']
	filename_fmt:     '{id}{title:? //}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://www.furaffinity.net'
	cookies_domain:   '.furaffinity.net'
	request_interval: '1.0'
}

pub const classes = [
	Class{
		...site
		name:        'FuraffinityGalleryExtractor'
		subcategory: 'gallery'
		pattern:     base_pattern + '/gallery/([^/?#]+)(?:\$|/(?!folder/))'
		example:     'https://www.furaffinity.net/gallery/USER/'
		new:         fn () Site {
			return &FuraffinityGallery{}
		}
	},
	Class{
		...site
		name:          'FuraffinityFolderExtractor'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{user!l}', 'Folders', '{folder_id}{folder_name:? //}']
		pattern:       base_pattern + r'/gallery/([^/?#]+)/folder/(\d+)(?:/([^/?#]+))?'
		example:       'https://www.furaffinity.net/gallery/USER/folder/12345/FOLDER'
		new:           fn () Site {
			return &FuraffinityFolder{}
		}
	},
	Class{
		...site
		name:          'FuraffinityScrapsExtractor'
		subcategory:   'scraps'
		directory_fmt: ['{category}', '{user!l}', 'Scraps']
		pattern:       base_pattern + '/scraps/([^/?#]+)'
		example:       'https://www.furaffinity.net/scraps/USER/'
		new:           fn () Site {
			return &FuraffinityScraps{}
		}
	},
	Class{
		...site
		name:          'FuraffinityFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{user!l}', 'Favorites']
		pattern:       base_pattern + r'/favorites/([^/?#]+)(/\d+/(?:next|prev))?'
		example:       'https://www.furaffinity.net/favorites/USER/'
		new:           fn () Site {
			return &FuraffinityFavorite{}
		}
	},
	Class{
		...site
		name:          'FuraffinityJournalsExtractor'
		subcategory:   'journals'
		directory_fmt: ['{category}', '{user!l}', 'Journals']
		archive_fmt:   'j_{id}'
		pattern:       base_pattern + r'/journals/([^/?#]+)(/\d+)?'
		example:       'https://www.furaffinity.net/journals/USER/'
		new:           fn () Site {
			return &FuraffinityJournals{}
		}
	},
	Class{
		...site
		name:          'FuraffinitySearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search}']
		pattern:       base_pattern + '/search(?:/([^/?#]+))?/?[?&]([^#]+)'
		example:       'https://www.furaffinity.net/search/?q=QUERY'
		new:           fn () Site {
			return &FuraffinitySearch{}
		}
	},
	Class{
		...site
		name:        'FuraffinityPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/(?:view|full)/(\d+)'
		example:     'https://www.furaffinity.net/view/12345/'
		new:         fn () Site {
			return &FuraffinityPost{}
		}
	},
	Class{
		...site
		name:          'FuraffinityJournalExtractor'
		subcategory:   'journal'
		directory_fmt: ['{category}', '{user!l}', 'Journals']
		archive_fmt:   'j_{id}'
		pattern:       base_pattern + r'/journal/(\d+)'
		example:       'https://www.furaffinity.net/journal/12345/'
		new:           fn () Site {
			return &FuraffinityJournal{}
		}
	},
	Class{
		...site
		name:           'FuraffinityUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + '/user/([^/?#]+)'
		example:        'https://www.furaffinity.net/user/USER/'
		new:            fn () Site {
			return &FuraffinityUser{}
		}
	},
	Class{
		...site
		name:        'FuraffinityFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/watchlist/by/([^/?#]+)'
		example:     'https://www.furaffinity.net/watchlist/by/USER/'
		new:         fn () Site {
			return &FuraffinityFollowing{}
		}
	},
	Class{
		...site
		name:        'FuraffinitySubmissionsExtractor'
		subcategory: 'submissions'
		pattern:     base_pattern + '(/msg/submissions(?:/[^/?#]+)?)'
		example:     'https://www.furaffinity.net/msg/submissions'
		new:         fn () Site {
			return &FuraffinitySubmissions{}
		}
	},
]

const cookies_names = ['a', 'b']

// State is what upstream keeps in the class FuraffinityExtractor itself.
@[heap]
struct State {
mut:
	warning bool = true
}

const state_ = &State{}

fn state() &State {
	return unsafe { state_ }
}

// Layout is the one of the site.
enum Layout {
	auto
	old
	new
}

struct Furaffinity {
	extractor.Extractor
mut:
	user          string
	offset        int
	external      bool
	html          bool // whether descriptions keep their HTML
	html_comments bool // whether comments keep their HTML
	layout        Layout
	favorite_id   i64
}

// FuraffinitySite is a site whose items() is post_items().
interface FuraffinitySite {
	Site
mut:
	furaffinity() &Furaffinity
	metadata() !Value
	// posts emits the IDs of all relevant posts.
	posts(emit Emit) !
	// parse_post returns the metadata of a post, or None.
	parse_post(post_id string) !Value
}

fn (mut x Furaffinity) furaffinity() &Furaffinity {
	return unsafe { &x }
}

fn (mut x Furaffinity) setup() ! {
	x.user = x.group(0)
	x.offset = 0
}

fn (mut x Furaffinity) init() ! {
	x.external = x.config('external', v(false)).truthy()
	x.html = x.config('descriptions') == v('html')
	x.html_comments = x.config('comments') == v('html')

	layout := x.config('layout')
	x.layout = if layout.truthy() && layout != v('auto') {
		if layout == v('old') { Layout.old } else { Layout.new }
	} else {
		Layout.auto
	}

	mut s := state()
	if s.warning {
		if !x.cookies_check(cookies_names) {
			x.log.warning("no 'a' and 'b' session cookies set")
		}
		s.warning = false
	}
}

// post_items is FuraffinityExtractor.items().
fn post_items(mut s FuraffinitySite) ! {
	mut x := s.furaffinity()
	metadata := s.metadata()!
	s.posts(fn [mut s, mut x, metadata] (post_id Value) ! {
		if x.offset > 0 {
			x.offset--
			return
		}
		post := s.parse_post(post_id.str())!
		if !post.truthy() {
			return
		}
		if metadata.truthy() {
			post.update(metadata)
		}
		url := post.pop('url').str()
		x.yield_directory(post)!
		x.yield_url(url, post)!

		// journals have no description, which ends gallery-dl with a KeyError
		if x.external && post.has('_description') {
			for link in text.extract_iter(post.get('_description').str(), 'href="http', '"') {
				x.yield_queue('http' + link, post)!
			}
		}
	})!
}

fn (mut x Furaffinity) metadata() !Value {
	return value.none_
}

fn (mut x Furaffinity) skip_files(num int) !int {
	x.offset += num
	return num
}

fn (mut x Furaffinity) parse_post(post_id string) !Value {
	url := '${x.root}/view/${post_id}/'
	page := x.request(url)!.text()
	mut extr := text.extract_from(page)

	if x.layout == .auto {
		x.layout = if extr.get('<meta ', '>').contains('http-equiv=') {
			Layout.old
		} else {
			Layout.new
		}
	}

	pos := page.index('>Download<') or {
		mut msg := extr.get('System Message', '</section>')
		if msg == '' {
			msg = extr.get('System Message', '</table>')
		}
		msg, _, _ = text.partition(text.remove_html(msg), ' . Continue ')
		x.log.warning('Unable to download post ${post_id} ("${msg}")')
		return value.none_
	}

	path := text.rextr(page, 'href="', '"', pos: pos)
	data := text.nameext_from_url(path, value.dict({
		'id':  v(text.parse_int(post_id))
		'url': v('https:' + path)
	}))

	if x.layout == .new {
		data.set('scraps', extr.get('class="minigallery-title', '</a>').contains('/scraps/'))
		data.set('artist_url', text.strip(extr.get('displayName" title=" ', ' "')))
		data.set('artist', extr.get('>', '<'))
		data.set('_description', extr.get('user-submitted-links">', '</section>'))
		data.set('views', text.parse_int(text.remove_html(extr.get('title="Views">', '</div>'))))
		data.set('favorites', text.parse_int(text.remove_html(extr.get('title="Favorites">',
			'</div>'))))
		data.set('rating', extr.get('inline c-contentRating--', '"'))
		// the names come first, then the values
		entries := text.split_html(extr.get('<span class="highlight">', '</div>'))
		size := entries.len / 2
		mut info := map[string]string{}
		for i in 0 .. size {
			info[text.lower(entries[i])] = entries[i + size]
		}
		width, _, height := text.partition(info['resolution'], 'x')
		data.set('fa_category', info['category'])
		data.set('fa_subcategory', info['theme'])
		data.set('species', info['species'])
		data.set('width', text.parse_int(width))
		data.set('height', text.parse_int(height))
		data.set('size', text.parse_bytes(value.slice(info['file size'], 0, -1)))
		data.set('tags', text.split_html(extr.get('>Keywords</div>', '</div>')))
		data.set('folders', extr.get('>Folders</div>', '<div class="comments-list">').split('</a>').map(text.remove_html(it)).filter(it != ''))
		data.set('comments', x.extract_comments(extr.get('id="comments-submission"',
			'<script type="text/javascript">')))
		data.set('title', text.unescape(extr.get('data-artwork-title="', '"')))
	} else {
		// old site layout
		data.set('scraps', extr.get('<!-- actions bar -->', '<table').contains('href="/scraps/'))
		data.set('title', text.unescape(extr.get('<h2>', '</h2>')))
		data.set('artist_url', text.strip(extr.get('title="', '"')))
		data.set('artist', extr.get('>', '<'))
		data.set('fa_category', text.strip(extr.get('<b>Category:</b>', '<')))
		data.set('theme', text.strip(extr.get('<b>Theme:</b>', '<')))
		data.set('species', text.strip(extr.get('<b>Species:</b>', '<')))
		data.set('gender', text.strip(extr.get('<b>Gender:</b>', '<')))
		data.set('favorites', text.parse_int(extr.get('<b>Favorites:</b>', '<')))
		data.set('views', text.parse_int(extr.get('<b>Views:</b>', '<')))
		data.set('width', text.parse_int(extr.get('<b>Resolution:</b>', 'x')))
		data.set('height', text.parse_int(extr.get('', '<')))
		data.set('tags', text.split_html(extr.get('id="keywords">', '</div>')).filter(it != ''))
		data.set('rating', extr.get('<img alt="', ' '))
		data.set('_description', extr.get('<td valign="top" align="left" width="70%" class="alt1" style="padding:8px">',
			'                               </td>'))
		data.set('comments', x.extract_comments(extr.get('<b>User comments</b>',
			'<script type="text/javascript">')))
		data.set('folders', []string{}) // folders not present in old layout
	}

	data.set('user', if x.user != '' { v(x.user) } else { data.get('artist_url') })
	timestamp, _, _ := text.partition(data.get('filename').str(), '.')
	data.set('date', dt.parse_ts(timestamp))
	data.set('description', process_description(data.get('_description').str(), x.html))
	thumbnail := text.rsplit(path, '/', 2)[1] or {
		return value.new_error('IndexError', 'list index out of range')
	}
	data.set('thumbnail', 'https://t.furaffinity.net/${post_id}@600-${thumbnail}.jpg')
	return data
}

fn (mut x Furaffinity) parse_journal(post_id string) !Value {
	url := '${x.root}/journal/${post_id}/'
	mut extr := text.extract_from(x.request(url)!.text())

	if x.layout == .auto {
		x.layout = if extr.get('<meta ', '>').contains('http-equiv=') {
			Layout.old
		} else {
			Layout.new
		}
	}

	mut msg := extr.get('>System Message', '</section>')
	if msg == '' {
		msg = extr.get('System Message', '</table>')
	}
	if msg != '' {
		msg, _, _ = text.partition(text.remove_html(msg), ' . Continue ')
		x.log.warning('Unable to download journal ${post_id} ("${msg}")')
		return value.none_
	}

	data := value.dict({
		'id':        v(text.parse_int(post_id))
		'extension': v('htm')
	})

	if x.layout == .new {
		data.set('artist_url', extr.get('-displayName-block" href="/user/', '/"'))
		data.set('artist', extr.get('-displayName">', '<'))
		data.set('title', text.unescape(extr.get('id="c-journalTitleTop__subject"><h3>', '<')))
		data.set('date', dt.parse_ts(extr.get('data-time="', '"')))
		data.set('rating', extr.get('alt="', ' '))
		data.set('url', 'text:' + extr.get('user-submitted-links">',
			'</div>\n                    </div>'))
		data.set('comments', x.extract_comments(extr.get('id="comments-journal"',
			'<script type="text/javascript">')))
	} else {
		data.set('title', text.unescape(extr.get('<div class="no_overflow">', '<')))
		data.set('artist_url', extr.get('-userName-block" href="/user/', '/"'))
		data.set('artist', extr.get('</span>', '<'))
		data.set('date', dt.parse_ts(extr.get('data-time="', '"')))
		data.set('rating', value.none_)
		data.set('url', 'text:' + text.strip(extr.get('<div class="journal-body">',
			'</div>\n                    </td>')))
		data.set('comments', x.extract_comments(extr.get('id="page-comments"',
			'id="add_comment_form"')))
	}

	data.set('user', if x.user != '' { v(x.user) } else { data.get('artist_url') })
	return data
}

fn process_description(description string, html bool) string {
	if html {
		return text.strip(description)
	}
	return text.unescape(text.remove_html(description, repl: '', sep: ''))
}

fn (x &Furaffinity) extract_comments(html string) Value {
	mut extr := text.extract_from(html)

	results := value.new_list()
	if x.layout == .new {
		for {
			ts := extr.get('data-timestamp="', '"')
			if ts == '' {
				break
			}
			results.push(value.dict({
				'date': v(dt.parse_ts(ts))
				'id':   v(extr.get('id="cid:', '"'))
				'user': v(extr.get('href="/user/', '/'))
				'text': v(process_description(extr.get('<div class="user-submitted-links">',
					'</div>\n            </comment-user-text>'), x.html_comments))
			}))
		}
	} else {
		for {
			cid := extr.get('id="cid:', '"')
			if cid == '' {
				break
			}
			results.push(value.dict({
				'id':   v(cid)
				'date': v(dt.parse_ts(extr.get('data-timestamp="', '"')))
				'user': v(extr.get('href="/user/', '/'))
				'text': v(process_description(extr.get('class="message-text">',
					'</div>\n        </td>\n    </tr>'), x.html_comments))
			}))
		}
	}
	return results
}

fn (mut x Furaffinity) pagination(path string, folder_ string, emit Emit) ! {
	mut num := 1
	folder := if folder_ == '' { '' } else { '/folder/${folder_}/a' }

	for {
		url := '${x.root}/${path}/${x.user}${folder}/${num}/'
		page := x.request(url)!.text()

		if !emit_ids(page, emit)! {
			return
		}
		num++
	}
}

// emit_ids emits the IDs of the posts of a page, and tells whether the last one is not empty.
fn emit_ids(page string, emit Emit) !bool {
	ids := text.extract_iter(page, 'id="sid-', '"')
	for post_id in ids {
		emit(v(post_id))!
	}
	return ids.len > 0 && ids.last() != ''
}

fn (mut x Furaffinity) pagination_favorites(start string, emit Emit) ! {
	mut path := '/favorites/${x.user}/' + start

	for path != '' {
		page := x.request(x.root + path)!.text()
		mut extr := text.extract_from(page)
		for {
			post_id := extr.get('id="sid-', '"')
			if post_id == '' {
				break
			}
			x.favorite_id = text.parse_int(extr.get('data-fav-id="', '"'))
			emit(v(post_id))!
		}

		if pos := page.index('type="submit">Next</button>') {
			path = text.rextr(page, '<form action="', '"', pos: pos)
			continue
		}
		path = text.extr(page, 'right" href="', '"')
	}
}

fn (mut x Furaffinity) pagination_journals(start string, emit Emit) ! {
	// as in gallery-dl, the number after the name of the user has no effect: it starts with a '/'
	mut pnum := text.parse_int(start, 1)
	mut path := '/journals/${x.user}/${pnum}'
	for {
		page := x.request(x.root + path)!.text()
		mut extr := text.extract_from(page)
		for {
			post_id := extr.get('<a href="#jid:', '"')
			if post_id == '' {
				break
			}
			emit(v(post_id))!
		}

		pnum++
		path = '/journals/${x.user}/${pnum}/'
		if !page.contains(path) {
			break
		}
	}
}

fn (mut x Furaffinity) pagination_search(query Value, emit Emit) ! {
	url := x.root + '/search/'
	data := value.dict({
		'page':            v(1)
		'order-by':        v('relevancy')
		'order-direction': v('desc')
		'range':           v('all')
		'range_from':      v('')
		'range_to':        v('')
		'rating-general':  v('1')
		'rating-mature':   v('1')
		'rating-adult':    v('1')
		'type-art':        v('1')
		'type-music':      v('1')
		'type-flash':      v('1')
		'type-story':      v('1')
		'type-photo':      v('1')
		'type-poetry':     v('1')
		'mode':            v('extended')
	})

	data.update(query)
	mut num := i64(1)
	if query.has('page') {
		num = text.parse_int(query.get('page'))
		data.set('page', num)
	}

	for {
		page := x.request(url, method: 'POST', data: data)!.text()

		if !emit_ids(page, emit)! {
			return
		}

		if data.has('next_page') {
			num++
			data.set('page', num)
		} else {
			data.set('next_page', 'Next')
		}
	}
}

// FuraffinityGallery is for a furaffinity user's gallery.
struct FuraffinityGallery {
	Furaffinity
}

fn (mut x FuraffinityGallery) items() ! {
	post_items(mut x)!
}

fn (mut x FuraffinityGallery) posts(emit Emit) ! {
	x.pagination('gallery', '', emit)!
}

// FuraffinityFolder is for a FurAffinity folder.
struct FuraffinityFolder {
	Furaffinity
}

fn (mut x FuraffinityFolder) items() ! {
	post_items(mut x)!
}

fn (mut x FuraffinityFolder) metadata() !Value {
	return value.dict({
		'folder_id':   v(x.group(1))
		'folder_name': v(x.group(2))
	})
}

fn (mut x FuraffinityFolder) posts(emit Emit) ! {
	x.pagination('gallery', x.group(1), emit)!
}

// FuraffinityScraps is for a furaffinity user's scraps.
struct FuraffinityScraps {
	Furaffinity
}

fn (mut x FuraffinityScraps) items() ! {
	post_items(mut x)!
}

fn (mut x FuraffinityScraps) posts(emit Emit) ! {
	x.pagination('scraps', '', emit)!
}

// FuraffinityFavorite is for a furaffinity user's favorites.
struct FuraffinityFavorite {
	Furaffinity
}

fn (mut x FuraffinityFavorite) items() ! {
	post_items(mut x)!
}

fn (mut x FuraffinityFavorite) posts(emit Emit) ! {
	x.pagination_favorites(x.group(1), emit)!
}

fn (mut x FuraffinityFavorite) parse_post(post_id string) !Value {
	post := x.Furaffinity.parse_post(post_id)!
	if post.truthy() {
		post.set('favorite_id', x.favorite_id)
	}
	return post
}

// FuraffinityJournals is for a furaffinity user's journal entries.
struct FuraffinityJournals {
	Furaffinity
}

fn (mut x FuraffinityJournals) items() ! {
	post_items(mut x)!
}

fn (mut x FuraffinityJournals) posts(emit Emit) ! {
	x.pagination_journals(x.group(1), emit)!
}

fn (mut x FuraffinityJournals) parse_post(post_id string) !Value {
	return x.parse_journal(post_id)!
}

// FuraffinitySearch is for furaffinity search results.
struct FuraffinitySearch {
	Furaffinity
mut:
	query Value
}

fn (mut x FuraffinitySearch) setup() ! {
	x.Furaffinity.setup()!
	x.query = text.parse_query(x.group(1))
	if x.user != '' && !x.query.has('q') {
		x.query.set('q', text.unquote(x.user))
	}
}

fn (mut x FuraffinitySearch) items() ! {
	post_items(mut x)!
}

fn (mut x FuraffinitySearch) metadata() !Value {
	return value.dict({
		'search': x.query.get('q')
	})
}

fn (mut x FuraffinitySearch) posts(emit Emit) ! {
	x.pagination_search(x.query, emit)!
}

// FuraffinityPost is for individual posts on furaffinity.
struct FuraffinityPost {
	Furaffinity
}

fn (mut x FuraffinityPost) items() ! {
	post_items(mut x)!
}

fn (mut x FuraffinityPost) posts(emit Emit) ! {
	post_id := x.user
	x.user = ''
	emit(v(post_id))!
}

// FuraffinityJournal is for a single furaffinity journal.
struct FuraffinityJournal {
	Furaffinity
}

fn (mut x FuraffinityJournal) items() ! {
	post_items(mut x)!
}

fn (mut x FuraffinityJournal) posts(emit Emit) ! {
	post_id := x.user
	x.user = ''
	emit(v(post_id))!
}

fn (mut x FuraffinityJournal) parse_post(post_id string) !Value {
	return x.parse_journal(post_id)!
}

// FuraffinityUser is for furaffinity user profiles.
struct FuraffinityUser {
	Furaffinity
}

fn (mut x FuraffinityUser) items() ! {
	base := x.root
	user := x.user + '/'
	x.dispatch_extractors([
		['FuraffinityGalleryExtractor', '${base}/gallery/${user}'],
		['FuraffinityScrapsExtractor', '${base}/scraps/${user}'],
		['FuraffinityFavoriteExtractor', '${base}/favorites/${user}'],
		['FuraffinityJournalsExtractor', '${base}/journals/${user}'],
	], default: ['gallery'])!
}

// FuraffinityFollowing is for a furaffinity user's watched users.
struct FuraffinityFollowing {
	Furaffinity
}

fn (mut x FuraffinityFollowing) items() ! {
	mut url := '${x.root}/watchlist/by/${x.user}/'
	data := value.dict({
		'_extractor': v('FuraffinityUserExtractor')
	})

	for {
		page := x.request(url)!.text()

		for path in text.extract_iter(page, '<a href="', '"') {
			x.yield_queue(x.root + path, data)!
		}

		path := text.rextr(page, 'action="', '"')
		if url.ends_with(path) {
			return
		}
		url = x.root + path
	}
}

// FuraffinitySubmissions is for new furaffinity submissions.
struct FuraffinitySubmissions {
	Furaffinity
}

fn (mut x FuraffinitySubmissions) items() ! {
	post_items(mut x)!
}

fn (mut x FuraffinitySubmissions) posts(emit Emit) ! {
	x.user = ''
	x.pagination_submissions(x.root + x.group(0), emit)!
}

fn (mut x FuraffinitySubmissions) pagination_submissions(url_ string, emit Emit) ! {
	mut url := url_
	next_new := re.re(r'>Next \d+</a>')
	next_old := re.re(r'>&gt;&gt;&gt; Next \d+ &gt;&gt;')

	for {
		page := x.request(url)!.text()

		for post_id in text.extract_iter(page, 'id="sid-', '"') {
			emit(v(post_id))!
		}

		m := next_new.search(page) or { next_old.search(page) or { break } }
		path := text.rextr(page, 'href="', '"', pos: m.start())
		url = x.root + text.unescape(path)
	}
}
