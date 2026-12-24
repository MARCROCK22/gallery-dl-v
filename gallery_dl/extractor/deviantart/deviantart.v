// Copyright 2015-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.deviantart.com/
module deviantart

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.http
import gallery_dl.mimetypes
import gallery_dl.re
import gallery_dl.text
import gallery_dl.unicodedata
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:(?:www\.)?(?:fx)?deviantart\.com/(?!watch/)([\w-]+)|(?!www\.)([\w-]+)\.(?:fx)?deviantart\.com)'
const stash_pattern = r'(?:https?://)?(?:(?:www\.)?deviantart\.com/stash|sta\.s(h))/([a-z0-9]+)'
const default_avatar = 'https://a.deviantart.net/avatars/default.gif'

// site is what the classes have in common.
const site = Class{
	category:       'deviantart'
	directory_fmt:  ['{category}', '{username}']
	filename_fmt:   '{category}_{index}_{title}.{extension}'
	root:           'https://www.deviantart.com'
	cookies_domain: '.deviantart.com'
}

pub const classes = [
	Class{
		...site
		name:           'DeviantartUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + '/?\$'
		example:        'https://www.deviantart.com/USER'
		new:            fn () Site {
			return &DeviantartUser{}
		}
	},
	Class{
		...site
		name:        'DeviantartGalleryExtractor'
		subcategory: 'gallery'
		archive_fmt: 'g_{_username}_{index}.{extension}'
		pattern:     base_pattern + r'/gallery(?:/all|/recommended-for-you)?/?(\?(?!q=|catpath=scraps).*)?$'
		example:     'https://www.deviantart.com/USER/gallery/'
		new:         fn () Site {
			return &DeviantartGallery{}
		}
	},
	Class{
		...site
		name:        'DeviantartAvatarExtractor'
		subcategory: 'avatar'
		archive_fmt: 'a_{_username}_{index}'
		pattern:     base_pattern + '/avatar'
		example:     'https://www.deviantart.com/USER/avatar/'
		new:         fn () Site {
			return &DeviantartAvatar{}
		}
	},
	Class{
		...site
		name:        'DeviantartBackgroundExtractor'
		subcategory: 'background'
		archive_fmt: 'b_{index}'
		pattern:     base_pattern + '/ba(?:nner|ckground)'
		example:     'https://www.deviantart.com/USER/banner/'
		new:         fn () Site {
			return &DeviantartBackground{}
		}
	},
	Class{
		...site
		name:          'DeviantartFolderExtractor'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{username}', '{folder[title]}']
		archive_fmt:   'F_{folder[uuid]}_{index}.{extension}'
		pattern:       base_pattern + '/gallery/([^/?#]+)/([^/?#]+)'
		example:       'https://www.deviantart.com/USER/gallery/12345/TITLE'
		new:           fn () Site {
			return &DeviantartFolder{}
		}
	},
	Class{
		...site
		name:        'DeviantartStashExtractor'
		subcategory: 'stash'
		archive_fmt: '{index}.{extension}'
		pattern:     stash_pattern
		example:     'https://www.deviantart.com/stash/abcde'
		new:         fn () Site {
			return &DeviantartStash{}
		}
	},
	Class{
		...site
		name:          'DeviantartFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{username}', 'Favourites']
		archive_fmt:   'f_{_username}_{index}.{extension}'
		pattern:       base_pattern + r'/favourites(?:/all|/?\?catpath=)?/?$'
		example:       'https://www.deviantart.com/USER/favourites/'
		new:           fn () Site {
			return &DeviantartFavorite{}
		}
	},
	Class{
		...site
		name:          'DeviantartCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{username}', 'Favourites', '{collection[title]}']
		archive_fmt:   'C_{collection[uuid]}_{index}.{extension}'
		pattern:       base_pattern + '/favourites/([^/?#]+)/([^/?#]+)'
		example:       'https://www.deviantart.com/USER/favourites/12345/TITLE'
		new:           fn () Site {
			return &DeviantartCollection{}
		}
	},
	Class{
		...site
		name:          'DeviantartJournalExtractor'
		subcategory:   'journal'
		directory_fmt: ['{category}', '{username}', 'Journal']
		archive_fmt:   'j_{_username}_{index}.{extension}'
		pattern:       base_pattern + r'/(?:posts(?:/journals)?|journal)/?(?:\?.*)?$'
		example:       'https://www.deviantart.com/USER/posts/journals/'
		new:           fn () Site {
			return &DeviantartJournal{}
		}
	},
	Class{
		...site
		name:          'DeviantartStatusExtractor'
		subcategory:   'status'
		directory_fmt: ['{category}', '{username}', 'Status']
		filename_fmt:  '{category}_{index}_{title}_{date}.{extension}'
		archive_fmt:   'S_{_username}_{index}.{extension}'
		pattern:       base_pattern + '/posts/statuses'
		example:       'https://www.deviantart.com/USER/posts/statuses/'
		new:           fn () Site {
			return &DeviantartStatus{}
		}
	},
	Class{
		...site
		name:          'DeviantartTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', 'Tags', '{search_tags}']
		archive_fmt:   'T_{search_tags}_{index}.{extension}'
		pattern:       r'(?:https?://)?www\.deviantart\.com/tag/([^/?#]+)'
		example:       'https://www.deviantart.com/tag/TAG'
		new:           fn () Site {
			return &DeviantartTag{}
		}
	},
	Class{
		...site
		name:        'DeviantartWatchExtractor'
		subcategory: 'watch'
		pattern:     r'(?:https?://)?(?:www\.)?deviantart\.com/(?:watch/deviations|notifications/watch)()()'
		example:     'https://www.deviantart.com/watch/deviations'
		new:         fn () Site {
			return &DeviantartWatch{}
		}
	},
	Class{
		...site
		name:        'DeviantartWatchPostsExtractor'
		subcategory: 'watch-posts'
		pattern:     r'(?:https?://)?(?:www\.)?deviantart\.com/watch/posts()()'
		example:     'https://www.deviantart.com/watch/posts'
		new:         fn () Site {
			return &DeviantartWatchPosts{}
		}
	},
	Class{
		...site
		name:        'DeviantartDeviationExtractor'
		subcategory: 'deviation'
		archive_fmt: 'g_{_username}_{index}.{extension}'
		pattern:     base_pattern + r'/(art|journal|status-update)/(?:[^/?#]+-)?(\d+)|(?:https?://)?(?:www\.)?(?:fx)?deviantart\.com/(?:view/|deviation/|view(?:-full)?\.php/*\?(?:[^#]+&)?id=)(\d+)|(?:https?://)?fav\.me/([0-9a-z]+)'
		example:     'https://www.deviantart.com/USER/art/TITLE-12345'
		new:         fn () Site {
			return &DeviantartDeviation{}
		}
	},
	Class{
		...site
		name:          'DeviantartScrapsExtractor'
		subcategory:   'scraps'
		directory_fmt: ['{category}', '{username}', 'Scraps']
		archive_fmt:   's_{_username}_{index}.{extension}'
		pattern:       base_pattern + r'/gallery/(?:\?catpath=)?scraps\b'
		example:       'https://www.deviantart.com/USER/gallery/scraps'
		new:           fn () Site {
			return &DeviantartScraps{}
		}
	},
	Class{
		...site
		name:          'DeviantartSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search_tags}']
		archive_fmt:   'Q_{search_tags}_{index}.{extension}'
		pattern:       r'(?:https?://)?www\.deviantart\.com/search(?:/deviations)?/?\?([^#]+)'
		example:       'https://www.deviantart.com/search?q=QUERY'
		new:           fn () Site {
			return &DeviantartSearch{}
		}
	},
	Class{
		...site
		name:        'DeviantartGallerySearchExtractor'
		subcategory: 'gallery-search'
		archive_fmt: 'g_{_username}_{index}.{extension}'
		pattern:     base_pattern + r'/gallery/?\?(q=[^#]+)'
		example:     'https://www.deviantart.com/USER/gallery?q=QUERY'
		new:         fn () Site {
			return &DeviantartGallerySearch{}
		}
	},
	Class{
		...site
		name:        'DeviantartFollowingExtractor'
		subcategory: 'following'
		pattern:     base_pattern + '/(?:about#)?watching'
		example:     'https://www.deviantart.com/USER/about#watching'
		new:         fn () Site {
			return &DeviantartFollowing{}
		}
	},
]

const cookies_names = ['auth', 'auth_secure', 'userinfo']

// State is what upstream keeps in the class DeviantartExtractor itself.
@[heap]
struct State {
mut:
	last_request f64
}

const state = &State{}

// Journals tells what the text of a journal becomes.
enum Journals {
	html
	text
	none_
}

// Deviantart is the base of the deviantart extractors.
@[heap]
struct Deviantart {
	extractor.Extractor
mut:
	user   string
	offset int

	jwt              bool
	flat             bool
	extra            bool
	quality          string // what replaces the match of quality_re, '' for nothing
	quality_re       &re.Regex = unsafe { nil }
	original         bool
	original_images  bool // the original only where it is an image
	previews         bool
	previews_images  bool // previews of images too
	intermediary     bool
	comments_avatars bool
	comments         bool
	journals         Journals

	api           &DeviantartOAuthAPI = unsafe { nil }
	is_group      bool
	premium_cache map[string]Value
	no_premium    bool // there is no way to access premium content
	auto_unwatch  bool
	unwatch       []string
}

// DeviationSite is a site whose items() is deviation_items().
interface DeviationSite {
	Site
mut:
	deviantart() &Deviantart
	// deviations emits all relevant Deviation-objects, or folder_urls().
	deviations(emit Emit) !
	// prepare adjusts the contents of a Deviation-object.
	prepare(deviation Value) !
}

fn (mut x Deviantart) deviantart() &Deviantart {
	return unsafe { &x }
}

fn (mut x Deviantart) setup() ! {
	x.user = text.lower(if x.group(0) != '' { x.group(0) } else { x.group(1) })
}

fn (mut x Deviantart) init() ! {
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		return x.unblocked_request(url, a)!
	}

	x.jwt = x.config('jwt', v(false)).truthy()
	x.flat = x.config('flat', v(true)).truthy()
	x.extra = x.config('extra', v(false)).truthy()
	quality := x.config('quality', v('100'))
	original := x.config('original', v(false))
	previews := x.config('previews', v(false))
	x.intermediary = x.config('intermediary', v(true)).truthy()
	x.comments_avatars = x.config('comments-avatars', v(false)).truthy()
	x.comments = x.comments_avatars || x.config('comments', v(false)).truthy()

	x.api = new_oauth_api(mut x)!

	x.auto_unwatch = x.config('auto-unwatch').truthy()

	if quality.truthy() {
		if quality == v('png') {
			x.quality = '-fullview.png?'
			x.quality_re = re.re(r'-fullview\.[a-z0-9]+\?')
		} else {
			x.quality = ',q_${quality}'
			x.quality_re = re.re(r',q_\d+')
		}
	}

	x.original = original.truthy()
	x.original_images = original.is_str() && text.lower(original.s).starts_with('image')

	x.previews = previews.truthy()
	x.previews_images = previews == v('all')

	journals := x.config('journals', v('html'))
	x.journals = if journals == v('html') {
		.html
	} else if journals == v('text') {
		.text
	} else {
		.none_
	}
}

// unblocked_request is what upstream's request() is: it has `fatal=False` unless told otherwise.
fn (mut x Deviantart) unblocked_request(url string, a RequestArgs) !&http.Response {
	for {
		response := x.base_request(url, RequestArgs{
			...a
			fatal: if a.fatal == .yes { .no } else { a.fatal }
		})!
		if response.status != 403 || !response.content()!.bytestr().contains('Request blocked.') {
			return response
		}
		x.wait(seconds: 300, reason: 'CloudFront block')!
	}
	return http.null_response(url, '')
}

fn (mut x Deviantart) skip_files(num int) !int {
	x.offset += num
	return num
}

fn (mut x Deviantart) login() ! {
	x.logged_in()!
}

// logged_in is login(), and tells whether there is an account.
fn (mut x Deviantart) logged_in() !bool {
	if x.cookies_check(cookies_names) {
		return true
	}

	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('deviantart._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password)!
		},
			exp: 28 * 86400
			mem: false
		)!)
		return true
	}
	return false
}

fn (mut x Deviantart) login_impl(username string, password util.Secret) !Value {
	x.log.info('Logging in as ${username}')

	mut url := 'https://www.deviantart.com/users/login'
	page := x.request(url)!.text()

	// username
	mut data := x.hidden_inputs(page)
	data.set('username', username)
	data.set('password', '')
	data.set('remember', 'on')

	x.sleep(2.0, 'login (username)')
	url = 'https://www.deviantart.com/_sisu/do/step2'
	mut response := x.request(url, method: 'POST', data: data)!
	if response.url.contains('st_err=user') {
		return exception.authorization()
	}

	// password
	data = x.hidden_inputs(response.text())
	data.set('username', '')
	data.set('password', password.str())
	data.set('remember', 'on')

	x.sleep(2.0, 'login (password)')
	url = 'https://www.deviantart.com/_sisu/do/signin'
	response = x.request(url, method: 'POST', data: data)!

	if response.history.len == 0 {
		if response.content()!.bytestr().contains('<title>Access to this page has been deni') {
			return exception.authorization('CAPTCHA required')
		}
		return exception.authentication()
	}

	return extractor.cookie_dict(x.cookies)
}

// hidden_inputs are the names and values of the hidden fields of a form.
fn (mut x Deviantart) hidden_inputs(html string) Value {
	data := value.new_dict()
	for item in text.extract_iter(html, '<input type="hidden" name="', '"/>') {
		name, _, val := text.partition(item, '" value="')
		data.set(name, text.unescape(val))
	}

	challenge := data.get('challenge')
	if challenge.truthy() && challenge != v('0') {
		x.log.warning('Login requires solving a CAPTCHA')
		x.log.debug(challenge.str())
	}
	return data
}

// deviation_items is DeviantartExtractor.items().
fn deviation_items(mut s DeviationSite) ! {
	mut x := s.deviantart()
	if x.user != '' {
		group := x.config('group', v(true))
		if group.truthy() {
			user := x.cached_user_details(x.user)!
			if user.truthy() {
				x.user = user.at('username')!.str()
				x.is_group = false
			} else if group == v('skip') {
				x.log.info("Skipping group '${x.user}'")
				return exception.abort()
			} else {
				x.subcategory = 'group-' + x.subcategory
				x.is_group = true
			}
		}
	}

	s.deviations(fn [mut s] (deviation Value) ! {
		deviation_item(mut s, deviation)!
	})!
}

fn deviation_item(mut s DeviationSite, deviation Value) ! {
	mut x := s.deviantart()
	if deviation.is_tuple() {
		x.yield_queue(deviation.idx(0)!.str(), deviation.idx(1)!)!
		return
	}

	if deviation.at('is_deleted')!.truthy() {
		// prevent crashing in case the deviation really is deleted
		x.log.debug('Skipping ${deviation.at('deviationid')!} (deleted)')
		return
	}

	if deviation.get('tier_access') == v('locked') {
		x.log.debug('Skipping ${deviation.at('deviationid')!} (access locked)')
		return
	}

	if deviation.has('premium_folder_data') {
		data := x.fetch_premium(deviation)!
		if !data.truthy() {
			return
		}
		deviation.update(data)
	}

	s.prepare(deviation)!
	x.yield_directory(deviation)!

	if deviation.has('content') {
		content := x.extract_content(deviation)!
		x.commit(deviation, content)!
	} else if x.original && deviation.at('is_downloadable')!.truthy() {
		content := x.api.deviation_download(deviation, none)!
		deviation.set('is_original', true)
		x.commit(deviation, content)!
	}

	videos := deviation.get('videos')
	if videos.truthy() {
		mut video := value.none_
		mut best := i64(0)
		for i, item in videos.iter()! {
			quality := text.parse_int(value.slice(item.at('quality')!.to_str()!, 0, -1))
			if i == 0 || quality > best {
				video = item
				best = quality
			}
		}
		deviation.set('is_original', false)
		x.commit(deviation, video)!
	}

	if deviation.has('flash') {
		deviation.set('is_original', true)
		x.commit(deviation, deviation.at('flash')!)!
	}

	if x.journals != .none_ {
		journal := x.extract_journal(deviation)!
		if journal.truthy() {
			if x.extra {
				deviation.set('_journal', journal.at('html')!)
			}
			deviation.set('is_original', true)
			if x.journals == .html {
				x.commit_journal_html(deviation, journal)!
			} else {
				x.commit_journal_text(deviation, journal)!
			}
		}
	}

	if x.comments_avatars {
		for comment in deviation.at('comments')!.iter()! {
			user := comment.at('user')!
			name := text.lower(user.at('username')!.as_str('lower')!)
			if user.at('usericon')! == v(default_avatar) {
				x.log.debug("Skipping avatar of '${name}' (default)")
				continue
			}
			x.cache_update('deviantart._user_details-${name}', user, mem: true)

			comment.set('_extractor', 'DeviantartAvatarExtractor')
			x.yield_queue('${x.root}/${name}/avatar/', comment)!
		}
	}

	if x.previews && deviation.has('preview') {
		preview := deviation.at('preview')!
		deviation.set('is_preview', true)
		if x.previews_images {
			x.commit(deviation, preview)!
		} else {
			mtype := mimetypes.guess_type('a.' + or_empty(deviation.get('extension'))) or { '' }
			if mtype != '' && !mtype.starts_with('image/') {
				x.commit(deviation, preview)!
			}
		}
		deviation.delete('is_preview')
	}

	if !x.extra {
		return
	}

	// ref: https://www.deviantart.com
	//      /developers/http/v1/20210526/object/editor_text
	// the value of "features" is a JSON string with forward
	// slashes escaped
	mut text_content := value.none_
	if deviation.has('text_content') {
		features := deviation.at('text_content', 'body', 'features')!.as_str('replace')!
		text_content = v(features.replace('\\/', '/'))
	}
	for txt in [text_content, deviation.get('description'), deviation.get('_journal')] {
		if txt.is_none() {
			continue
		}
		for m in re.re(stash_pattern).finditer(txt.s) {
			url := text.ensure_http_scheme(m.group(0))
			deviation.set('_extractor', 'DeviantartStashExtractor')
			x.yield_queue(url, deviation)!
		}
	}
}

fn (mut x Deviantart) prepare(deviation Value) ! {
	if !deviation.has('index') {
		x.prepare_index(deviation) or {
			if value.error_name(err) != 'KeyError' {
				return err
			}
			deviation.set('index', 0)
			deviation.set('index_base36', '0')
		}
	}
	if !deviation.has('index_base36') {
		deviation.set('index_base36', util.b36encode(u64(deviation.at('index')!.int())))
	}

	x.prepare_username(deviation)!

	published_time := text.parse_int(deviation.at('published_time')!)
	deviation.set('published_time', published_time)
	deviation.set('date', dt.parse_ts(published_time))

	if x.comments {
		comments := if deviation.at('stats', 'comments')!.truthy() {
			x.extract_comments(deviation.at('deviationid')!.str(), 'deviation')!
		} else {
			value.tuple([])
		}
		deviation.set('comments', comments)
	}

	// filename metadata
	sub := re.re(r'\W')
	title := text.lower(deviation.at('title')!.as_str('lower')!)
	author := text.lower(deviation.at('author', 'username')!.as_str('lower')!)
	deviation.set('filename', sub.sub('_', title) + '_by_' + sub.sub('_', author) + '_d' +
		deviation.at('index_base36')!.str())
}

fn (mut x Deviantart) prepare_index(deviation Value) ! {
	url := deviation.at('url')!.as_str('startswith')!
	if url.starts_with('https://www.deviantart.com/stash/') || url.starts_with('https://sta.sh') {
		src := deviation.at('content', 'src')!.as_str('split')!
		filename := v(src.split('/')).idx(5)!.str()
		index_base36 := value.slice(filename.all_before('-'), 1)
		deviation.set('index_base36', index_base36)
		deviation.set('index', util.b36decode(index_base36)!)
	} else {
		_, _, index := text.rpartition(url, '-')
		deviation.set('index', text.parse_int(index))
	}
}

fn (mut x Deviantart) prepare_username(deviation Value) ! {
	if x.user != '' {
		deviation.set('username', x.user)
		deviation.set('_username', text.lower(x.user))
	} else {
		username := deviation.at('author', 'username')!
		deviation.set('username', username)
		deviation.set('_username', text.lower(username.as_str('lower')!))
	}
}

fn (mut x Deviantart) commit(deviation Value, source Value) ! {
	url := source.at('src')!.to_str()!
	name := source.get('filename').or_(v(url)).str()
	target := source.copy()
	target.set('filename', deviation.at('filename')!)
	deviation.set('target', target)
	extension := text.ext_from_url(name)
	deviation.set('extension', extension)
	target.set('extension', extension)
	if !deviation.has('is_original') {
		deviation.set('is_original', !url.contains('/v1/'))
	}
	x.yield_url(url, deviation)!
}

fn (mut x Deviantart) commit_journal_html(deviation Value, journal Value) ! {
	title := text.escape(deviation.at('title')!.as_str('replace')!)
	url := deviation.at('url')!.str()
	thumbs := deviation.get('thumbs').or_(deviation.get('files'))
	mut shadow := ''
	if thumbs.truthy() {
		thumb := thumbs.idx(0)!
		shadow = journal_shadow(thumb.at('src')!.str(), thumb.at('width')!.str(),
			thumb.at('height')!.str())
	}

	if !journal.at('html')!.truthy() {
		x.log.warning('${deviation.at('index')!}: Empty journal content')
	}
	mut html := journal.at('html')!.as_str('startswith')!

	mut css := ''
	mut cls := 'journal-green'
	if journal.has('css') {
		css = journal.at('css')!.str()
		cls = 'withskin'
	} else if html.starts_with('<style') {
		css, _, html = text.partition(html, '</style>')
		_, _, css = text.partition(css, '>')
		cls = 'withskin'
	}

	mut needle := ''
	mut header := ''
	date := deviation.at('date')!.str()
	if value.slice(html, 0, 250).contains('<div class="boxtop journaltop">') {
		needle = '<div class="boxtop journaltop">'
		header = journal_header_custom(title, url, date)
	} else {
		needle = '<div usr class="gr">'
		username := deviation.at('author', 'username')!.str()
		urlname := deviation.get('username').or_(v(text.lower(username))).str()
		header = journal_header(title, url, '${x.root}/${urlname}/', username, date)
	}

	if html.contains(needle) {
		html = html.replace_once(needle, header)
	} else {
		html = journal_html_extra(header, html)
	}

	html = journal_html(title, html, shadow, css, cls)

	deviation.set('extension', 'htm')
	x.yield_url(html, deviation)!
}

fn (mut x Deviantart) commit_journal_text(deviation Value, journal Value) ! {
	if !journal.at('html')!.truthy() {
		x.log.warning('${deviation.at('index')!}: Empty journal content')
	}
	mut html := journal.at('html')!.as_str('rpartition')!
	if html.starts_with('<style') {
		_, _, html = text.partition(html, '</style>')
	}
	head, _, tail := text.rpartition(html, '<script')
	lines := if head != '' { head } else { tail }
	content := lines.split('<br />').map(text.unescape(text.remove_html(it))).join('\n')
	txt := journal_text(deviation.at('title')!.str(), deviation.at('author', 'username')!.str(),
		deviation.at('date')!.str(), content)

	deviation.set('extension', 'txt')
	x.yield_url(txt, deviation)!
}

// extract_journal is a dict with the 'html' of the journal, or None.
fn (mut x Deviantart) extract_journal(deviation Value) !Value {
	if deviation.has('excerpt') {
		// # empty 'html'
		//  return x.api.deviation_content(deviation.at('deviationid')!.str(), none)!

		page := if deviation.has('_page') {
			deviation.pop('_page').str()
		} else {
			x.limited_request(deviation.at('url')!.str())!.text()
		}

		// extract journal html from webpage
		html := text.extr(page, '<h2>Literature Text</h2></span><div>', '</div></section></div></div>')
		if html != '' {
			return value.dict({
				'html': v(html)
			})
		}

		viewer := ' data-editor-viewer="1"'
		if pos := page.index(viewer) {
			if value.slice(page[pos + viewer.len..], 1).contains(viewer) {
				content := text.rextr(page, '>', '</div></div></div><div class="', pos: pos)
				if content != '' {
					return value.dict({
						'html': v(content)
					})
				}
			}
		}

		x.log.debug('${deviation.at('index')!}: Failed to extract journal HTML from webpage. Falling back to __INITIAL_STATE__ markup.')

		// parse __INITIAL_STATE__ as fallback
		initial_state := util.json_loads(text.extr(page, 'window.__INITIAL_STATE__ = JSON.parse("',
			'");\n').replace('\\\\', '\\').replace("\\'", "'").replace('\\"', '"'))!
		deviations := initial_state.at('@@entities', 'deviation')!.values()
		if deviations.len == 0 {
			return value.new_error('KeyError', "'popitem(): dictionary is empty'")
		}
		content := deviations.last().at('textContent')!

		markup := x.textcontent_to_html(deviation, content)!
		if markup.truthy() {
			return value.dict({
				'html': markup
			})
		}
		excerpt := content.at('excerpt')!.as_str('replace')!
		return value.dict({
			'html': v(excerpt.replace('\n', '<br />'))
		})
	}

	if deviation.has('body') {
		return value.dict({
			'html': deviation.pop('body')
		})
	}
	return value.none_
}

fn (mut x Deviantart) textcontent_to_html(deviation Value, content Value) !Value {
	html := content.at('html')!
	markup := get(html, 'markup')!

	if !markup.truthy() || markup.idx(0)! != v('{') {
		return markup
	}

	if html.at('type')! == v('tiptap') {
		if res := tiptap_to_html(markup.str()) {
			return v(res)
		} else {
			x.log.traceback(err)
			x.log.error("${deviation.at('index')!}: '${exception.name(err)}: ${err.msg()}'")
		}
	}

	x.log.warning("${deviation.at('index')!}: Unsupported '${html.at('type')!}' markup.")
	return value.none_
}

fn (mut x Deviantart) extract_content(deviation Value) !Value {
	content := deviation.at('content')!

	if x.original && deviation.at('is_downloadable')!.truthy() {
		if x.original_images {
			x.update_content_image(deviation, content)!
		} else {
			x.update_content_default(deviation, content)!
		}
		return content
	}

	if x.jwt {
		x.update_token(deviation, content)!
		return content
	}

	mut src := content.at('src')!.as_str('startswith')!
	if src.starts_with('https://images-wixmp-') {
		if x.intermediary && deviation.at('index')!.compare(v(790677560))! <= 0 {
			// https://github.com/r888888888/danbooru/issues/4069
			intermediary, count := re.re(r'(/f/[^/]+/[^/]+)/v\d+/.*').subn(r'/intermediary\1', src, 1)
			if count > 0 {
				deviation.set('is_original', false)
				deviation.set('_fallback', [src])
				src = intermediary
			}
		}
		if x.quality != '' {
			x.quality_re.check_repl(x.quality)!
			src = x.quality_re.sub(x.quality, src, 1)
		}
		src = re.re(r',blur_\d+').sub('', src, 1)
		content.set('src', src)
	}

	return content
}

fn (mut x Deviantart) find_folder(folders Value, name string, uuid string) !Value {
	if uuid != '' && uuid.runes().all(unicodedata.is_decimal(it)) {
		pattern := re.compile('(?i)' + re.escape(name).replace(r'\-', '[^a-z0-9]+') + '$') or {
			return value.new_error('error', err.msg())
		}
		for folder in folders.arr() {
			if _ := pattern.match_(folder.at('name')!.str()) {
				return folder
			} else if folder.get('has_subfolders').truthy() {
				for subfolder in folder.at('subfolders')!.iter()! {
					if _ := pattern.match_(subfolder.at('name')!.str()) {
						return subfolder
					}
				}
			}
		}
	} else {
		for folder in folders.arr() {
			if folder.at('folderid')! == v(uuid) {
				return folder
			} else if folder.get('has_subfolders').truthy() {
				for subfolder in folder.at('subfolders')!.iter()! {
					if subfolder.at('folderid')! == v(uuid) {
						return subfolder
					}
				}
			}
		}
	}
	return exception.not_found('folder')
}

// folder_urls emits tuples of the URL of a folder and its data, for the extractor `class_name`.
fn (mut x Deviantart) folder_urls(folders Value, category string, class_name string, emit Emit) ! {
	base := '${x.root}/${x.user}/${category}/'
	for folder in folders.iter()! {
		folder.set('_extractor', class_name)
		url := '${base}${folder.at('folderid')!}/${folder.at('name')!}'
		emit(value.tuple([v(url), folder]))!
	}
}

fn (mut x Deviantart) update_content_default(deviation Value, content Value) ! {
	mut public := ?bool(none)
	if deviation.has('premium_folder_data') || deviation.has('tier_access')
		|| deviation.get('is_mature').truthy() {
		public = false
	}

	data := x.api.deviation_download(deviation, public)!
	content.update(data)
	deviation.set('is_original', true)
}

fn (mut x Deviantart) update_content_image(deviation Value, content Value) ! {
	data := x.api.deviation_download(deviation, none)!
	url := data.at('src')!.as_str('partition')!.all_before('?')
	mtype := mimetypes.guess_type(url) or { '' }
	if mtype.starts_with('image/') {
		content.update(data)
		deviation.set('is_original', true)
	}
}

// update_token replaces the JWT to be able to remove width/height limits.
//
// All credit goes to @Ironchest337
// for discovering and implementing this method
fn (mut x Deviantart) update_token(deviation Value, content Value) ! {
	src := content.at('src')!.as_str('partition')!
	mut url, sep, _ := text.partition(src, '/v1/')
	if sep == '' {
		return
	}

	// 'images-wixmp' returns 401 errors, but just 'wixmp' still works
	url = url.replace_once('//images-wixmp', '//wixmp')

	//  header = b'{"typ":"JWT","alg":"none"}'
	_, _, path := text.partition(url, '/f/')
	payload := '{"sub":"urn:app:","iss":"urn:app:","obj":[[{"path":"/f/' + path +
		'"}]],"aud":["urn:service:file.download"]}'

	deviation.set('_fallback', [src])
	deviation.set('is_original', true)
	pl := util.b64encode(payload.bytes())
	// base64 of 'header' is precomputed as 'eyJ0eX...'
	content.set('src', '${url}?token=eyJ0eXAiOiJKV1QiLCJhbGciOiJub25lIn0.${pl}.')
}

fn (mut x Deviantart) extract_comments(target_id string, target_type string) !Value {
	mut results := value.none_
	mut comment_ids := [value.none_]

	for comment_ids.len > 0 {
		comments := x.api.comments(target_id, target_type, comment_ids.pop(), 0)!

		if results.truthy() {
			results.extend(comments)
		} else {
			results = comments
		}

		// parent comments, i.e. nodes with at least one child
		mut parents := []Value{}
		for c in comments.arr() {
			parents << c.at('parentid')!
		}
		// comments with more than one reply
		mut replies := []Value{}
		for c in comments.arr() {
			id := c.at('commentid')!
			if c.at('replies')!.truthy() && id !in replies {
				replies << id
			}
		}
		// add comment UUIDs with replies that are not parent to any node
		for id in replies {
			if id !in parents {
				comment_ids << id
			}
		}
	}

	return results
}

// limited_request limits HTTP requests to one every 2 seconds.
fn (mut x Deviantart) limited_request(url string, a RequestArgs) !&http.Response {
	mut s := unsafe { state }
	diff := dt.time() - s.last_request
	if diff < 2.0 {
		x.sleep(2.0 - diff, 'request')
	}
	response := x.request(url, a)!
	s.last_request = dt.time()
	return response
}

fn (mut x Deviantart) fetch_premium(deviation Value) !Value {
	if x.no_premium {
		return value.none_
	}
	deviation_id := deviation.at('deviationid')!.str()
	if data := x.premium_cache[deviation_id] {
		return data
	}

	if x.api.refresh_token_key == '' {
		x.log.warning('Unable to access premium content (no refresh-token)')
		x.no_premium = true
		return value.none_
	}

	dev := x.api.deviation(deviation_id, false)!
	folder := deviation.at('premium_folder_data')!
	username := dev.at('author', 'username')!.str()

	// premium_folder_data is no longer present when user has access (#5063)
	mut has_access := !dev.has('premium_folder_data') || folder.at('has_access')!.truthy()

	if !has_access && folder.at('type')! == v('watchers') && x.config('auto-watch').truthy() {
		if x.auto_unwatch {
			x.unwatch << username
		}
		if x.api.user_friends_watch(username)! {
			has_access = true
			x.log.info('Watching ${username} for premium folder access')
		} else {
			x.log.warning('Error when trying to watch ${username}. Try again with a new refresh-token')
		}
	}

	if has_access {
		x.log.info('Fetching premium folder data')
	} else {
		x.log.warning('Unable to access premium content (type: ${folder.at('type')!})')
	}

	x.api.gallery(username, folder.at('gallery_id')!.to_str()!, 0, fn [mut x, has_access] (item Value) ! {
		id := item.at('deviationid')!.str()
		x.premium_cache[id] = if has_access { item } else { value.none_ }
	}, public: false)!

	return x.premium_cache[deviation_id] or { value.none_ }
}

// finalize is upstream's _unwatch_premium().
fn (mut x Deviantart) finalize(status int) ! {
	if !x.auto_unwatch {
		return
	}
	for username in x.unwatch {
		x.log.info('Unwatching ${username}')
		x.api.user_friends_unwatch(username)!
	}
}

// eclipse_to_oauth emits the Deviation-object of the OAuth API for one of the Eclipse API.
fn (mut x Deviantart) eclipse_to_oauth(mut eclipse_api DeviantartEclipseAPI, obj Value, emit Emit) ! {
	deviation := if has(obj, 'deviation')! { obj.at('deviation')! } else { obj }
	id := deviation.at('deviationId')!
	username := deviation.at('author', 'username')!
	kind := if deviation.at('isJournal')!.truthy() { 'journal' } else { 'art' }
	data := eclipse_api.deviation_extended_fetch(id, username, kind)!
	deviation_uuid := data.at('deviation', 'extended', 'deviationUuid')!.to_str()!
	emit(x.api.deviation(deviation_uuid, none)!)!
}

fn unescape_json(json string) string {
	return json.replace('\\"', '"').replace("\\'", "'").replace('\\\\', '\\')
}

fn (mut x Deviantart) user_details(name string) Value {
	profile := x.cached_user_profile(name) or { return value.none_ }
	return profile.at('user') or { value.none_ }
}

fn (mut x Deviantart) cached_user_details(name string) !Value {
	return x.cache('deviantart._user_details-${name}', fn [mut x, name] () !Value {
		return x.user_details(name)
	})!
}

fn (mut x Deviantart) cached_user_profile(name string) !Value {
	return x.cache('deviantart.user_profile-${name}', fn [mut x, name] () !Value {
		return x.api.user_profile(name)!
	})!
}

struct DeviantartUser {
	Deviantart
}

fn (mut x DeviantartUser) items() ! {
	base := '${x.root}/${x.user}/'
	x.dispatch_extractors([
		['DeviantartAvatarExtractor', base + 'avatar'],
		['DeviantartBackgroundExtractor', base + 'banner'],
		['DeviantartGalleryExtractor', base + 'gallery'],
		['DeviantartScrapsExtractor', base + 'gallery/scraps'],
		['DeviantartJournalExtractor', base + 'posts'],
		['DeviantartStatusExtractor', base + 'posts/statuses'],
		['DeviantartFavoriteExtractor', base + 'favourites'],
	], default: ['gallery'])!
}

// --------------------------------------------------------------------
// OAuth

struct DeviantartGallery {
	Deviantart
}

fn (mut x DeviantartGallery) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartGallery) deviations(emit Emit) ! {
	if x.flat && !x.is_group {
		x.api.gallery_all(x.user, x.offset, emit)!
		return
	}
	folders := x.api.cached_gallery_folders(x.user)!
	x.folder_urls(folders, 'gallery', 'DeviantartFolderExtractor', emit)!
}

struct DeviantartAvatar {
	Deviantart
}

fn (mut x DeviantartAvatar) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartAvatar) deviations(emit Emit) ! {
	name := text.lower(x.user)
	user := x.cached_user_details(name)!
	if !user.truthy() {
		return
	}

	icon := user.at('usericon')!.as_str('rpartition')!
	if icon == default_avatar {
		x.log.debug("Skipping avatar of '${name}' (default)")
		return
	}

	_, sep, tail := text.rpartition(icon, '?')
	index := if sep == '' { '0' } else { tail }

	mut formats := x.config('formats')
	if !formats.truthy() {
		url := icon.replace_once('/avatars/', '/avatars-big/')
		emit(make_avatar(url, user, index, ''))!
		return
	}

	if formats.is_str() {
		formats = v(formats.s.replace(' ', '').split(','))
	}

	mut results := []Value{}
	for item in formats.iter()! {
		mut format, _, ext := text.rpartition(item.as_str('rpartition')!, '.')
		if format != '' {
			format = '-' + format
		}
		first := v(name).idx(0)!.s.replace('-', '_')
		second := v(name).idx(1)!.s.replace('-', '_')
		url := 'https://a.deviantart.net/avatars${format}/${first}/${second}/${name}.${ext}?${index}'
		results << make_avatar(url, user, index, format)
	}
	for deviation in results {
		emit(deviation)!
	}
}

// make_avatar is upstream's _make_deviation().
fn make_avatar(url string, user Value, index string, format string) Value {
	return value.dict({
		'author':          user
		'da_category':     v('avatar')
		'index':           v(text.parse_int(index))
		'is_deleted':      v(false)
		'is_downloadable': v(false)
		'published_time':  v(0)
		'title':           v('avatar' + format)
		'stats':           value.dict({
			'comments': v(0)
		})
		'content':         value.dict({
			'src': v(url)
		})
	})
}

struct DeviantartBackground {
	Deviantart
}

fn (mut x DeviantartBackground) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartBackground) deviations(emit Emit) ! {
	profile := x.cached_user_profile(text.lower(x.user)) or { return }
	cover := profile.at('cover_deviation', 'cover_deviation') or { return }
	emit(cover)!
}

struct DeviantartFolder {
	Deviantart
mut:
	folder      Value
	folder_id   string
	folder_name string
}

fn (mut x DeviantartFolder) setup() ! {
	x.Deviantart.setup()!
	x.folder_id = x.group(2)
	x.folder_name = text.unquote(x.group(3))
}

fn (mut x DeviantartFolder) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartFolder) deviations(emit Emit) ! {
	folders := x.api.cached_gallery_folders(x.user)!
	folder := x.find_folder(folders, x.folder_name, x.folder_id)!

	// Leaving this here for backwards compatibility
	x.folder = value.dict({
		'title':       folder.at('name')!
		'uuid':        folder.at('folderid')!
		'index':       v(x.folder_id)
		'owner':       v(x.user)
		'parent_uuid': folder.at('parent')!
	})

	if folder.get('subfolder').truthy() {
		x.folder.set('parent_folder', folder.at('parent_folder')!)
		x.archive_fmt = 'F_{folder[parent_uuid]}_{index}.{extension}'

		if x.flat {
			x.directory_fmt = ['{category}', '{username}', '{folder[parent_folder]}']
		} else {
			x.directory_fmt = ['{category}', '{username}', '{folder[parent_folder]}', '{folder[title]}']
		}
	}

	if folder.get('has_subfolders').truthy() && x.config('subfolders', v(true)).truthy() {
		subfolders := folder.at('subfolders')!
		for subfolder in subfolders.iter()! {
			subfolder.set('parent_folder', folder.at('name')!)
			subfolder.set('subfolder', true)
		}
		x.folder_urls(subfolders, 'gallery', 'DeviantartFolderExtractor', emit)!
	}

	x.api.gallery(x.user, folder.at('folderid')!.to_str()!, x.offset, emit)!
}

fn (mut x DeviantartFolder) prepare(deviation Value) ! {
	x.Deviantart.prepare(deviation)!
	deviation.set('folder', x.folder)
}

struct DeviantartStash {
	Deviantart
}

fn (mut x DeviantartStash) setup() ! {
	x.user = ''
}

// skip_files is None.
fn (mut x DeviantartStash) skip_files(num int) !int {
	return 0
}

fn (mut x DeviantartStash) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartStash) deviations(emit Emit) ! {
	x.stash(x.group(0) != '', x.group(1), value.none_, emit)!
}

// stash is deviations() for a deviation or folder. `folder_data` is that of the folder it is from.
fn (mut x DeviantartStash) stash(legacy_url bool, id string, folder_data Value, emit Emit) ! {
	mut stash_id := id
	mut stash_data := folder_data
	mut page := ''
	if legacy_url && stash_id[0] == `2` {
		response := x.limited_request('https://sta.sh/' + stash_id)!
		stash_id = response.url.all_after_last('/')
		page = response.text()
	} else {
		page = x.limited_request('https://www.deviantart.com/stash/' + stash_id)!.text()
	}

	if v(stash_id).idx(0)! == v('0') {
		uuid := text.extr(page, '//deviation/', '"')
		if uuid != '' {
			deviation := x.api.deviation(uuid, none)!
			deviation.set('_page', page)
			deviation.set('index', text.parse_int(text.extr(page, '\\"deviationId\\":', ',')))

			deviation.set('stash_id', stash_id)
			if stash_data.truthy() {
				folder := stash_data.at('folder')!
				deviation.set('stash_name', folder.at('name')!)
				deviation.set('stash_folder', folder.at('folderId')!)
				deviation.set('stash_parent', folder.at('parentId')!.or_(v(0)))
				deviation.set('stash_description', folder.at('richDescription', 'excerpt')!)
			} else {
				deviation.set('stash_name', '')
				deviation.set('stash_description', '')
				deviation.set('stash_folder', 0)
				deviation.set('stash_parent', 0)
			}

			emit(deviation)!
			return
		}
	}

	mut data := text.extr(page, ',\\"stash\\":', ',\\"@@')
	stash_data = value.none_
	if data != '' {
		if data.ends_with(':{}') {
			end := data[..data.len - 2].last_index('}') or { -1 }
			data = data[..end + 1]
		}
		stash_data = util.json_loads(unescape_json(data))!
	}

	for sid in text.extract_iter(page, 'href="https://www.deviantart.com/stash/', '"') {
		if sid == stash_id || sid.ends_with('#comments') {
			continue
		}
		x.stash(false, sid, stash_data, emit)!
	}
}

struct DeviantartFavorite {
	Deviantart
}

fn (mut x DeviantartFavorite) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartFavorite) deviations(emit Emit) ! {
	if x.flat {
		x.api.collections_all(x.user, x.offset, emit)!
		return
	}
	folders := x.api.cached_collections_folders(x.user)!
	x.folder_urls(folders, 'favourites', 'DeviantartCollectionExtractor', emit)!
}

struct DeviantartCollection {
	Deviantart
mut:
	collection      Value
	collection_id   string
	collection_name string
}

fn (mut x DeviantartCollection) setup() ! {
	x.Deviantart.setup()!
	x.collection_id = x.group(2)
	x.collection_name = text.unquote(x.group(3))
}

fn (mut x DeviantartCollection) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartCollection) deviations(emit Emit) ! {
	folders := x.api.cached_collections_folders(x.user)!
	folder := x.find_folder(folders, x.collection_name, x.collection_id)!
	x.collection = value.dict({
		'title': folder.at('name')!
		'uuid':  folder.at('folderid')!
		'index': v(x.collection_id)
		'owner': v(x.user)
	})
	x.api.collections(x.user, folder.at('folderid')!.to_str()!, x.offset, emit)!
}

fn (mut x DeviantartCollection) prepare(deviation Value) ! {
	x.Deviantart.prepare(deviation)!
	deviation.set('collection', x.collection)
}

struct DeviantartJournal {
	Deviantart
}

fn (mut x DeviantartJournal) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartJournal) deviations(emit Emit) ! {
	x.api.browse_user_journals(x.user, x.offset, emit)!
}

struct DeviantartStatus {
	Deviantart
}

fn (mut x DeviantartStatus) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartStatus) deviations(emit Emit) ! {
	x.api.user_statuses(x.user, x.offset, fn [mut x, emit] (status Value) ! {
		x.process_status(status, emit)!
	})!
}

fn (mut x DeviantartStatus) process_status(status Value, emit Emit) ! {
	items := get(status, 'items')!
	if items.truthy() { // do not trust is_share
		for item in items.iter()! {
			// shared deviations/statuses
			if has(item, 'deviation')! {
				emit(copied(item.at('deviation')!)!)!
			}
			if has(item, 'status')! {
				x.process_status(copied(item.at('status')!)!, emit)!
			}
		}
	}
	// assume is_deleted == true means necessary fields are missing
	if status.at('is_deleted')!.truthy() {
		x.log.warning('Skipping status ${status.get('statusid')} (deleted)')
		return
	}
	emit(status)!
}

fn (mut x DeviantartStatus) prepare(deviation Value) ! {
	if deviation.has('deviationid') {
		x.Deviantart.prepare(deviation)!
		return
	}

	if deviation.has('url') {
		path := v(deviation.at('url')!.as_str('split')!.split('/'))
		mut index := path.idx(-1)!
		if !index.truthy() {
			index = path.idx(-2)!
		}
		deviation.set('index', text.parse_int(index))
	} else {
		deviation.set('index', 0)
	}

	x.prepare_username(deviation)!

	date := dt.parse_iso(deviation.at('ts')!)
	deviation.set('date', date)
	deviation.set('published_time', i64(dt.to_ts(date)))

	deviation.set('da_category', 'Status')
	deviation.set('category_path', 'status')
	deviation.set('is_downloadable', false)
	deviation.set('title', 'Status Update')

	comments_count := deviation.get_or('comments_count', 0)
	deviation.delete('comments_count')
	deviation.set('stats', value.dict({
		'comments': comments_count
	}))
	if x.comments {
		comments := if comments_count.truthy() {
			x.extract_comments(deviation.at('statusid')!.str(), 'status')!
		} else {
			value.tuple([])
		}
		deviation.set('comments', comments)
	}
}

struct DeviantartTag {
	Deviantart
mut:
	tag string
}

fn (mut x DeviantartTag) setup() ! {
	x.tag = text.unquote(x.group(0))
}

fn (mut x DeviantartTag) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartTag) deviations(emit Emit) ! {
	x.api.browse_tags(x.tag, x.offset, emit)!
}

fn (mut x DeviantartTag) prepare(deviation Value) ! {
	x.Deviantart.prepare(deviation)!
	deviation.set('search_tags', x.tag)
}

struct DeviantartWatch {
	Deviantart
}

fn (mut x DeviantartWatch) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartWatch) deviations(emit Emit) ! {
	x.api.browse_deviantsyouwatch(0, emit)!
}

struct DeviantartWatchPosts {
	Deviantart
}

fn (mut x DeviantartWatchPosts) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartWatchPosts) deviations(emit Emit) ! {
	x.api.browse_posts_deviantsyouwatch(0, emit)!
}

// --------------------------------------------------------------------
// Eclipse

struct DeviantartDeviation {
	Deviantart
}

// skip_files is None.
fn (mut x DeviantartDeviation) skip_files(num int) !int {
	return 0
}

fn (mut x DeviantartDeviation) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartDeviation) deviations(emit Emit) ! {
	deviation_id := if x.group(3) != '' {
		x.group(3)
	} else if x.group(4) != '' {
		x.group(4)
	} else if x.group(5).starts_with('d') {
		util.b36decode(x.group(5)[1..])!.str()
	} else {
		x.group(5)
	}

	mut url := '${x.root}/view/${deviation_id}/'
	if x.user != '' {
		type_ := if x.group(2) != '' { x.group(2) } else { 'art' }
		url = '${x.root}/${x.user}/${type_}/${deviation_id}'
	}

	x.login()!
	page := x.limited_request(url, notfound: x.cls.subcategory)!.text()
	uuid := text.extr(page, '"deviationUuid\\":\\"', '\\')
	if uuid == '' {
		return exception.not_found('deviation')
	}

	deviation := x.api.deviation(uuid, none)!
	deviation.set('_page', page)
	deviation.set('index_file', 0)
	deviation.set('num', 1)
	deviation.set('count', 1)

	additional_media := text.extr(page, ',\\"additionalMedia\\":', '}],\\"')
	if additional_media == '' {
		emit(deviation)!
		return
	}

	x.filename_fmt = '{category}_{index}_{index_file}_{title}_{num:>02}.{extension}'
	x.archive_fmt = 'g_{_username}_{index}{index_file:?_//}.{extension}'

	posts := util.json_loads(unescape_json(additional_media) + '}]')!
	deviation.set('count', 1)
	mut medias := value.new_dict()
	mut original := value.none_
	if posts.truthy() {
		for post in posts.iter()! {
			if get(post, 'type')! == v('video') {
				mut eclipse_api := new_eclipse_api(mut x.deviantart())
				medias = eclipse_api.deviation_media(deviation_id)!
				break
			}
		}
		deviation.set('count', 1 + posts.len())
		original = deviation.copy()
		original.delete('content')
		original.delete('videos')
		original.delete('flash')
	}
	emit(deviation)!

	for i, post in posts.iter()! {
		file_id := post.at('fileId')!
		dev := original.copy()
		dev.set('num', i + 2)
		dev.set('index_file', file_id)
		dev.set('is_downloadable', false)

		// the keys of `medias` are str
		mut media := if file_id.is_str() { get(medias, file_id.s)! } else { value.none_ }
		if !media.truthy() {
			media = post.at('media')!
		}
		mut videos := []Value{}
		types := get(media, 'types')!
		if types.truthy() {
			for fmt in types.iter()! {
				if get(fmt, 't')! != v('video') {
					continue
				}
				videos << value.dict({
					'src':      fmt.at('b')!
					'quality':  fmt.get('q').or_(v('${fmt.get_or('h', 0)}p'))
					'duration': fmt.get('d')
					'filesize': fmt.get('f')
				})
			}
		}
		if videos.len > 0 {
			dev.set('videos', videos)
		} else {
			uri, _ := eclipse_media(post.at('media')!, 'fullview')!
			dev.set('content', value.dict({
				'src': v(uri)
			}))
			if post.get('type') == v('video') {
				x.log.warning('${deviation_id}: Unable to extract video URL of file ${post.get('filename').or_(file_id)}; falling back to preview image. Provide login credentials or session cookies to be able to access it.')
			}
		}
		emit(dev)!
	}
}

struct DeviantartScraps {
	Deviantart
}

fn (mut x DeviantartScraps) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartScraps) deviations(emit Emit) ! {
	x.login()!

	mut eclipse_api := new_eclipse_api(mut x.deviantart())
	eclipse_api.gallery_scraps(x.user, x.offset, fn [mut x, mut eclipse_api, emit] (obj Value) ! {
		x.eclipse_to_oauth(mut eclipse_api, obj, emit)!
	})!
}

struct DeviantartSearch {
	Deviantart
mut:
	query  Value
	search Value
}

fn (mut x DeviantartSearch) setup() ! {
	// upstream takes the query from the user, which is in lower case
	x.Deviantart.setup()!
	x.query = text.parse_query(x.user)
	x.search = x.query.get_or('q', '')
	x.user = ''
}

// skip_files is None.
fn (mut x DeviantartSearch) skip_files(num int) !int {
	return 0
}

fn (mut x DeviantartSearch) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartSearch) deviations(emit Emit) ! {
	logged_in := x.logged_in()!

	mut eclipse_api := new_eclipse_api(mut x.deviantart())
	to_oauth := fn [mut x, mut eclipse_api, emit] (obj Value) ! {
		x.eclipse_to_oauth(mut eclipse_api, obj, emit)!
	}
	if logged_in {
		eclipse_api.search_deviations(x.query, to_oauth)!
	} else {
		x.search_html(x.query, to_oauth)!
	}
}

fn (mut x DeviantartSearch) prepare(deviation Value) ! {
	x.Deviantart.prepare(deviation)!
	deviation.set('search_tags', x.search)
}

fn (mut x DeviantartSearch) search_html(params Value, emit Emit) ! {
	url := x.root + '/search'
	find := re.re(r'href="https://www.deviantart.com/([^/?#]+)/(art|journal)/(?:[^"]+-)?(\d+)')
	for {
		response := x.request(url, params: params)!

		if response.history.len > 0 && response.url.contains('/users/login') {
			return exception.abort('HTTP redirect to login page')
		}
		page := response.text()

		found := find.findall_groups(page)
		for i := 0; i < found.len - 3; i += 3 {
			emit(value.dict({
				'deviationId': v(found[i][2])
				'author':      value.dict({
					'username': v(found[i][0])
				})
				'isJournal':   v(found[i][1] == 'journal')
			}))!
		}

		cursor := text.extr(page, r'\"cursor\":\"', '\\')
		if cursor == '' {
			return
		}
		params.set('cursor', cursor)
	}
}

struct DeviantartGallerySearch {
	Deviantart
mut:
	query  string
	search Value
}

fn (mut x DeviantartGallerySearch) setup() ! {
	x.Deviantart.setup()!
	x.query = x.group(2)
}

fn (mut x DeviantartGallerySearch) items() ! {
	deviation_items(mut x)!
}

fn (mut x DeviantartGallerySearch) deviations(emit Emit) ! {
	x.login()!

	mut eclipse_api := new_eclipse_api(mut x.deviantart())
	query := text.parse_query(x.query)
	x.search = query.at('q')!

	order := query.get_or('sort', 'most-recent')
	eclipse_api.galleries_search(x.user, x.search, x.offset, order, fn [mut x, mut eclipse_api, emit] (obj Value) ! {
		x.eclipse_to_oauth(mut eclipse_api, obj, emit)!
	})!
}

fn (mut x DeviantartGallerySearch) prepare(deviation Value) ! {
	x.Deviantart.prepare(deviation)!
	deviation.set('search_tags', x.search)
}

struct DeviantartFollowing {
	Deviantart
}

fn (mut x DeviantartFollowing) items() ! {
	mut api := new_oauth_api(mut x.deviantart())!

	api.user_friends(x.user, 0, fn [mut x] (user Value) ! {
		url := '${x.root}/${user.at('user', 'username')!}'
		user.set('_extractor', 'DeviantartUserExtractor')
		x.yield_queue(url, user)!
	})!
}
