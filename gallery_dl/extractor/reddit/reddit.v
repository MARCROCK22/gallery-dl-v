// Copyright 2017-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.reddit.com/
module reddit

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.logging
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?(?:\w+\.)?reddit\.com'

// site is what the classes have in common.
const site = Class{
	category:         'reddit'
	filename_fmt:     '{id}{num:? //>02} {title|link_title:[:220]}.{extension}'
	archive_fmt:      '{filename}'
	cookies_domain:   '.reddit.com'
	request_interval: '0.6'
}

pub const classes = [
	Class{
		...site
		name:          'RedditSubredditExtractor'
		subcategory:   'subreddit'
		directory_fmt: ['{category}', '{subreddit}']
		pattern:       base_pattern + r'(/r/[^/?#]+(?:/([a-z]+))?)/?(?:\?([^#]*))?(?:$|#)'
		example:       'https://www.reddit.com/r/SUBREDDIT/'
		new:           fn () Site {
			return &RedditSubreddit{}
		}
	},
	Class{
		...site
		name:          'RedditHomeExtractor'
		subcategory:   'home'
		directory_fmt: ['{category}', '{subreddit}']
		pattern:       base_pattern + r'((?:/([a-z]+))?)/?(?:\?([^#]*))?(?:$|#)'
		example:       'https://www.reddit.com/'
		new:           fn () Site {
			return &RedditHome{}
		}
	},
	Class{
		...site
		name:          'RedditUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', 'Users', '{user[name]}']
		pattern:       base_pattern + r'/u(?:ser)?/([^/?#]+)(/[a-z]+)?/?(?:\?([^#]*))?$'
		example:       'https://www.reddit.com/user/USER/'
		new:           fn () Site {
			return &RedditUser{}
		}
	},
	Class{
		...site
		name:          'RedditSubmissionExtractor'
		subcategory:   'submission'
		directory_fmt: ['{category}', '{subreddit}']
		pattern:       r'(?:https?://)?(?:(?:www\.)?(?:\w+\.)?reddit\.com/(?:(?:(?:r|u|user)/[^/?#]+/)?comments|gallery)|redd\.it)/([a-z0-9]+)'
		example:       'https://www.reddit.com/r/SUBREDDIT/comments/id/'
		new:           fn () Site {
			return &RedditSubmission{}
		}
	},
	Class{
		name:        'RedditImageExtractor'
		category:    'reddit'
		subcategory: 'image'
		archive_fmt: '{filename}'
		pattern:     r'(?:https?://)?((?:i|preview)\.redd\.it|i\.reddituploads\.com)/([^/?#]+)(\?[^#]*)?'
		example:     'https://i.redd.it/NAME.EXT'
		new:         fn () Site {
			return &RedditImage{}
		}
	},
	Class{
		name:        'RedditRedirectExtractor'
		category:    'reddit'
		subcategory: 'redirect'
		pattern:     base_pattern + '/(?:(r|u|user)/([^/?#]+))/s/([a-zA-Z0-9]{10})'
		example:     'https://www.reddit.com/r/SUBREDDIT/s/abc456GHIJ'
		new:         fn () Site {
			return &RedditRedirect{}
		}
	},
]

// Entry is a (submission, comments) tuple. Either of the two can be None in upstream's.
struct Entry {
	submission Value
	comments   Comments
}

// Comments are a list, or a generator that makes requests while it is read.
struct Comments {
	list      []Value
	generator ?fn (emit Emit) !
}

type EmitEntry = fn (Entry) !

fn (c Comments) truthy() bool {
	return c.generator != none || c.list.len > 0
}

// first is comments[0].
fn (c Comments) first() !Value {
	if c.generator != none {
		return value.new_error('TypeError', "'generator' object is not subscriptable")
	}
	return c.list[0] or { value.new_error('IndexError', 'list index out of range') }
}

fn (c Comments) each(emit Emit) ! {
	if generator := c.generator {
		generator(emit)!
	}
	for comment in c.list {
		emit(comment)!
	}
}

// Link is a URL in a submission or comment, with the metadata for it.
struct Link {
	url  Value
	data Value
}

// VideoSource tells which of upstream's methods is self._extract_video.
enum VideoSource {
	url
	ytdl
	dash
}

// Reddit is the base of the reddit extractors.
struct Reddit {
	extractor.Extractor
mut:
	api &RedditAPI = unsafe { nil }
	// the local variables of upstream's items()
	parentdir    bool
	previews     bool
	embeds       bool
	pinned       bool
	videos       bool
	video_source VideoSource
	selftext     bool
	visited      map[string]bool
	extra        []string
}

// RedditSite is a site whose items() is reddit_items().
interface RedditSite {
	Site
mut:
	reddit() &Reddit
	// submissions emits all (submission, comments) tuples.
	submissions(emit EmitEntry) !
}

fn (mut x Reddit) reddit() &Reddit {
	return unsafe { &x }
}

// reddit_items is RedditExtractor.items().
fn reddit_items(mut s RedditSite) ! {
	mut x := s.reddit()
	x.api = new_api(mut x)!

	x.parentdir = x.config('parent-directory').truthy()
	max_depth := x.config('recursion', v(0))
	x.previews = x.config('previews', v(true)).truthy()
	x.embeds = x.config('embeds', v(true)).truthy()
	x.pinned = x.config('pinned', v(true)).truthy()

	videos := x.config('videos', v('dash'))
	x.videos = videos.truthy()
	x.video_source = if videos == v('dash') {
		.dash
	} else if videos == v('ytdl') {
		.ytdl
	} else {
		.url
	}

	x.selftext = x.config('selftext').or_none(v(x.api.comments)).truthy()

	s.submissions(fn [mut x] (entry Entry) ! {
		x.entry_items(entry)!
	})!

	for depth := 0; x.extra.len > 0 && v(depth) != max_depth; depth++ {
		ids := x.extra.clone()
		x.extra = []
		for sid in ids {
			if sid !in x.visited {
				x.entry_items(x.api.submission(sid)!)!
			}
		}
	}
}

// entry_items is the part of items() for a submission and its comments.
fn (mut x Reddit) entry_items(entry Entry) ! {
	mut submission := entry.submission
	comments := entry.comments

	// upstream fails here when there is a comment without its submission
	if !x.pinned && (submission.get('pinned').truthy() || submission.get('stickied').truthy()) {
		x.log.debug('${submission.get('id')}: Skipping pinned submission')
		return
	}

	mut urls := []Link{}

	if submission.truthy() && submission.get_or('_media', true).truthy() {
		submission.set('comment', value.none_)
		submission.set('date', dt.parse_ts(submission.at('created_utc')!))
		x.yield_directory(submission)!
		x.visited[submission.at('id')!.str()] = true
		submission.set('num', 0)
		x.submission_items(submission, mut urls)!
	} else if x.parentdir {
		x.yield_directory(comments.first()!)!
	}

	if x.api.comments != 0 {
		if comments.truthy() && !submission.truthy() {
			submission = comments.first()!
			submission.setdefault('num', 0)
			if !x.parentdir {
				x.yield_directory(submission)!
			}
		}

		mut found := &Links{}
		comments.each(fn [mut x, submission, mut found] (comment Value) ! {
			x.comment_items(submission, comment, mut found)!
		})!
		urls << found.links
	}

	for link in urls {
		x.link_items(link)!
	}
}

// Links are those that a closure finds.
@[heap]
struct Links {
mut:
	links []Link
}

// submission_items sends the media of a submission itself, and adds its links to `urls`.
fn (mut x Reddit) submission_items(submission Value, mut urls []Link) ! {
	media := if submission.has('crosspost_parent_list') {
		submission.at('crosspost_parent_list')!.idx(-1) or { submission }
	} else {
		submission
	}

	url := media.at('url')!
	link := if url.is_str() { url.s } else { '' }
	if link.starts_with('https://i.redd.it/') || link.starts_with('https://preview.redd.it/') {
		text.nameext_from_url(link, submission)
		x.yield_url(link, submission)!
	} else if media.has('gallery_data') {
		x.extract_gallery(media, fn [mut x, submission] (file Value) ! {
			x.yield_media(file.str(), submission)!
		})!
	} else if x.embeds && media.has('media_metadata') {
		x.extract_embed(submission, media, fn [mut x, submission] (file Value) ! {
			x.yield_media(file.str(), submission)!
		})!
	} else if media.at('is_video')!.truthy() {
		if x.videos {
			text.nameext_from_url(link, submission)
			if !submission.get('extension').truthy() {
				submission.set('extension', 'mp4')
			}
			x.yield_url('ytdl:' + x.extract_video(media)!.to_str()!, submission)!
		}
	} else {
		src := if url.truthy() {
			''
		} else {
			text.extr(media.get('secure_media_embed').get('content').str(), 'src="', '"')
		}
		if src != '' {
			urls << Link{v(src), submission}
		} else if !submission.at('is_self')!.truthy() {
			urls << Link{url, submission}
		}
	}

	if x.selftext {
		txt := submission.at('selftext_html')!
		if txt.truthy() {
			for href in text.extract_iter(txt.str(), ' href="', '"') {
				urls << Link{v(href), submission}
			}
		}
	}
}

// yield_media sends a file of a gallery or an embedded one, with the next number.
fn (mut x Reddit) yield_media(url string, data Value) ! {
	data.set('num', data.at('num')!.int() + 1)
	text.nameext_from_url(url, data)
	x.yield_url(url, data)!
}

const video_embed = re.re(r'https://reddit\.com/link/([^/]+)/video/([^/]+)/player')

// comment_items sends the media of a comment, and adds its links to `urls`.
fn (mut x Reddit) comment_items(submission Value, comment Value, mut urls Links) ! {
	media := x.embeds && comment.has('media_metadata')
	body := comment.get('body_html').or_(comment.get('contentHTML'))
	html := if body.truthy() { body.str() } else { '' }
	href := html.contains(' href="')

	if !media && !href {
		return
	}

	data := submission.copy()
	data.set('comment', comment)
	date := dt.parse_ts(comment.get('created_utc'))
	comment.set('date', date)
	data.set('date', date)

	if media {
		x.extract_embed(data, comment, fn [mut x, data] (file Value) ! {
			x.yield_media(file.str(), data)!
		})!
		submission.set('num', data.at('num')!)
	}

	// The submission of somebody else in a user's posts has no 'num': a KeyError in upstream, too.
	if href {
		for url in text.extract_iter(html, ' href="', '"') {
			if x.embeds {
				if m := video_embed.match_(url) {
					data.set('num', data.at('num')!.int() + 1)
					x.yield_video_embed(data, comment, m)!
					continue
				}
			}
			urls.links << Link{v(url), data}
		}
		submission.set('num', data.at('num')!)
	}
}

// yield_video_embed sends what upstream's _extract_vembed() returns.
fn (mut x Reddit) yield_video_embed(data Value, comment Value, m re.Match) ! {
	link_id := value.slice(comment.at('link_id')!.str(), 3)
	url := 'ytdl:https://v.redd.it/link/${link_id}/asset/${m.group(2)}/HLSPlaylist.m3u8'
	data.set('_ytdl_manifest', 'hls')
	data.set('filename', m.group(2))
	data.set('extension', 'mp4')
	x.yield_url(url, data)!
}

// link_items sends a link to another extractor, or remembers it if it is that of a submission.
fn (mut x Reddit) link_items(link Link) ! {
	data := link.data
	mut url := if link.url.truthy() { link.url.str() } else { '' }
	if url == '' || url[0] == `#` {
		return
	}
	if url[0] == `/` {
		url = 'https://www.reddit.com' + url
	}
	if url.starts_with('https://www.reddit.com/message/compose')
		|| url.starts_with('https://reddit.com/message/compose')
		|| url.starts_with('https://preview.redd.it/') {
		return
	}

	if m := match_class('RedditSubmissionExtractor', url) {
		x.extra << m.group(1)
	} else if match_class('RedditUserExtractor', url) == none
		&& match_class('RedditSubredditExtractor', url) == none {
		if x.previews && data.has('preview') {
			data.set('_fallback', x.previews_of(data))
		}
		x.yield_queue(text.unescape(url), data)!
		data.delete('_fallback')
	}
}

// match_class is `CLASS.pattern.match(url)`.
fn match_class(name string, url string) ?re.Match {
	cls := extractor.class_named(name)?
	return cls.match_(url)
}

fn (mut x Reddit) extract_gallery(submission Value, emit Emit) ! {
	gallery := submission.at('gallery_data')!
	if gallery.is_none() {
		x.log.warning('gallery ${submission.at('id')!}: deleted')
		return
	}

	meta := submission.get('media_metadata')
	if meta.is_none() {
		x.log.warning("gallery ${submission.at('id')!}: missing 'media_metadata'")
		return
	}

	mut files := []Value{}
	for item in gallery.at('items')!.iter()! {
		media := meta.get(item.at('media_id')!.str())
		if media.truthy() {
			files << media
		}
	}
	if files.len == 0 {
		x.log.warning('gallery ${submission.at('id')!}: unspecified file order')
		files = meta.values()
	}

	for file in files {
		if file.at('status')! != v('valid') || !file.has('s') {
			// a file without an 'id' is a KeyError in upstream, too
			x.log.warning('gallery ${submission.at('id')!}: skipping item ${file.at('id')!} (status: ${file.at('status')!})')
			continue
		}
		src := file.at('s')!
		url := source_url(src)
		if url.truthy() {
			emit(v(url.str().all_before('?').replace_once('/preview.', '/i.')))!
		} else {
			x.log.error('gallery ${submission.at('id')!}: unable to fetch download URL for item ${file.at('id')!}')
			x.log.debug(src.str())
		}
	}
}

// source_url is the URL of an image, GIF, or video.
fn source_url(src Value) Value {
	return src.get('u').or_(src.get('gif')).or_(src.get('mp4'))
}

fn (mut x Reddit) extract_embed(submission Value, media Value, emit Emit) ! {
	meta := media.at('media_metadata')!
	if !meta.truthy() {
		return
	}

	for mid, data in meta.items() {
		if data.at('status')! != v('valid') {
			x.log.warning('embed ${submission.at('id')!}: skipping item ${mid} (status: ${data.get('status')})')
			continue
		}

		src := data.get('s')
		if src.truthy() {
			url := source_url(src)
			if url.truthy() {
				if url.str().contains('//external') {
					emit(url)!
				} else {
					emit(v(url.str().all_before('?').replace_once('/preview.', '/i.')))!
				}
			} else {
				x.log.error('embed ${submission.at('id')!}: unable to fetch download URL for item ${mid}')
				x.log.debug(src.str())
			}
		} else if data.get('dashUrl').truthy() {
			submission.set('_ytdl_manifest', 'dash')
			emit(v('ytdl:${data.get('dashUrl')}'))!
		} else if data.get('hlsUrl').truthy() {
			submission.set('_ytdl_manifest', 'hls')
			emit(v('ytdl:${data.get('hlsUrl')}'))!
		}
	}
}

fn (x &Reddit) extract_video(submission Value) !Value {
	return match x.video_source {
		.dash { extract_video_dash(submission)! }
		.ytdl { extract_video_ytdl(submission)! }
		.url { extract_video_url(submission)! }
	}
}

fn extract_video_ytdl(submission Value) !Value {
	return v('https://www.reddit.com' + submission.at('permalink')!.to_str()!)
}

fn extract_video_dash(submission Value) !Value {
	submission.set('_ytdl_extra', dict({
		'title': submission.at('title')!
	}))
	url := submission.at('secure_media', 'reddit_video', 'dash_url') or {
		return submission.at('url')!
	}
	submission.set('_ytdl_manifest', 'dash')
	return url
}

// extract_video_url is _extract_video() where nothing has replaced it.
fn extract_video_url(submission Value) !Value {
	submission.set('_ytdl_extra', dict({
		'title': submission.at('title')!
	}))
	return submission.at('url')!
}

// previews_of is _previews(). It keeps the URLs that it finds before an error.
fn (mut x Reddit) previews_of(post Value) []Value {
	mut urls := []Value{}
	video_previews(post, mut urls) or { x.log.debug('${value.error_name(err)}: ${err.msg()}') }
	image_previews(post, mut urls) or { x.log.debug('${value.error_name(err)}: ${err.msg()}') }
	return urls
}

fn video_previews(post Value, mut urls []Value) ! {
	preview := post.at('preview')!
	if preview.contains('reddit_video_preview') {
		video := preview.at('reddit_video_preview')!
		if video.contains('fallback_url') {
			urls << video.at('fallback_url')!
		}
		if video.contains('dash_url') {
			urls << v('ytdl:' + video.at('dash_url')!.to_str()!)
		}
		if video.contains('hls_url') {
			urls << v('ytdl:' + video.at('hls_url')!.to_str()!)
		}
	}
}

fn image_previews(post Value, mut urls []Value) ! {
	for image in post.at('preview', 'images')!.iter()! {
		variants := image.get('variants')
		if variants.has('gif') {
			urls << variants.at('gif', 'source', 'url')!
		}
		if variants.has('mp4') {
			urls << variants.at('mp4', 'source', 'url')!
		}
		urls << image.at('source', 'url')!
	}
}

struct RedditSubreddit {
	Reddit
}

fn (mut x RedditSubreddit) setup() ! {
	sub := x.group(1)
	if sub != '' {
		x.set_category(x.cls.category, x.cls.subcategory + '-' + sub)
	}
}

fn (mut x RedditSubreddit) items() ! {
	reddit_items(mut x)!
}

fn (mut x RedditSubreddit) submissions(emit EmitEntry) ! {
	subreddit, sub := x.group(0), x.group(1)
	params := text.parse_query(x.group(2))
	if sub == 'search' {
		x.kwdict.set('search_tags', params.get_or('q', ''))
		if !params.has('restrict_sr') {
			params.set('restrict_sr', '1')
		}
	}
	x.api.submissions_subreddit(subreddit, params, emit)!
}

struct RedditHome {
	RedditSubreddit
}

fn (mut x RedditHome) items() ! {
	reddit_items(mut x)!
}

struct RedditUser {
	Reddit
}

fn (mut x RedditUser) setup() ! {
	sub := x.group(1)
	if sub != '' {
		x.set_category(x.cls.category, x.cls.subcategory + '-' + sub[1..])
	}
}

fn (mut x RedditUser) items() ! {
	reddit_items(mut x)!
}

fn (mut x RedditUser) submissions(emit EmitEntry) ! {
	username := text.unquote(x.group(0))
	sub := x.group(1)
	user := x.api.user_about(username)!
	x.kwdict.set('user', user)

	name := user.get('name').or_(v(username)).str() + sub
	params := text.parse_query(x.group(2))
	only := sub !in ['/upvoted', '/downvoted', '/saved']
	if x.config('only', v(only)).truthy() {
		x.only(name, params, user, emit)!
	} else {
		x.api.submissions_user(name, params, emit)!
	}
}

// only emits what the user itself has posted.
fn (mut x RedditUser) only(name string, params Value, user Value, emit EmitEntry) ! {
	id := user.at('id') or { value.none_ }
	if !id.is_str() {
		if user.get('is_suspended').truthy() {
			return exception.raw(.not_found, 'Suspended User')
		}
		return exception.not_found('user')
	}
	uid := v('t2_' + id.s)

	x.api.submissions_user(name, params, fn [uid, emit] (entry Entry) ! {
		submission := entry.submission
		if submission.truthy() && submission.get('author_fullname') != uid {
			submission.set('_media', false)
		}
		all := value.new_list()
		entry.comments.each(fn [all] (comment Value) ! {
			all.push(comment)
		})!
		comments := all.arr().filter(it.get('author_fullname') == uid)
		if submission.truthy() || comments.len > 0 {
			emit(Entry{
				submission: submission
				comments:   Comments{
					list: comments
				}
			})!
		}
	})!
}

struct RedditSubmission {
	Reddit
}

fn (mut x RedditSubmission) items() ! {
	reddit_items(mut x)!
}

fn (mut x RedditSubmission) submissions(emit EmitEntry) ! {
	emit(x.api.submission(x.group(0))!)!
}

struct RedditImage {
	extractor.Extractor
mut:
	domain string
	path   string
	query  string
}

fn (mut x RedditImage) setup() ! {
	domain := x.group(0)
	x.path = x.group(1)
	if domain == 'preview.redd.it' {
		x.domain = 'i.redd.it'
		x.query = ''
	} else {
		x.domain = domain
		x.query = x.group(2)
	}
}

fn (mut x RedditImage) items() ! {
	url := 'https://${x.domain}/${x.path}${x.query}'
	data := text.nameext_from_url(url)
	x.yield_directory(data)!
	x.yield_url(url, data)!
}

struct RedditRedirect {
	extractor.Extractor
}

fn (mut x RedditRedirect) items() ! {
	mut sub_type := x.group(0)
	subreddit := x.group(1)
	share_url := x.group(2)
	if sub_type == 'u' {
		sub_type = 'user'
	}
	url := 'https://www.reddit.com/${sub_type}/${subreddit}/s/${share_url}'
	location := x.request_location(url, notfound: 'submission')!
	x.yield_queue(location, dict({
		'_extractor': v('RedditSubmissionExtractor')
	}))!
}

const api_root = 'https://oauth.reddit.com'
const default_client_id = '6N9uN0krSDE-ig'
const default_user_agent = 'Python:gallery-dl:0.8.4 (by /u/mikf1)'

// RedditAPI is an interface for the Reddit API.
//
// Ref: https://www.reddit.com/dev/api/
@[heap]
struct RedditAPI {
	log          &logging.Logger
	comments     i64
	morecomments bool
mut:
	extractor     &Reddit
	root          string
	headers       http.Headers
	oauth         bool // whether authenticate() does something
	client_id     Value
	refresh_token Value
	warn_429      bool
}

fn new_api(mut x Reddit) !&RedditAPI {
	mut a := &RedditAPI{
		extractor:    x.reddit()
		log:          x.log
		comments:     text.parse_int(x.config('comments', v(0)))
		morecomments: x.config('morecomments', v(false)).truthy()
	}

	client_id := x.config('client-id')
	if x.config('api') == v('rest') || !client_id.truthy() {
		a.root = 'https://www.reddit.com'
		a.log.debug('Using REST API')
		return a
	}

	a.oauth = true
	a.root = api_root

	a.client_id = client_id
	mut kind := 'default'
	mut hidden := default_client_id
	if client_id == v(default_client_id) {
		a.headers.set('User-Agent', default_user_agent)
		a.warn_429 = true
	} else {
		user_agent := x.config('user-agent-oauth').or_(x.config('user-agent'))
		if user_agent.is_none() {
			a.headers.set_none('User-Agent')
		} else {
			a.headers.set('User-Agent', user_agent.str())
		}
		kind = 'custom'
		hidden = value.slice(client_id.str(), 0, 5) + '*'.repeat(int_max(client_id.len() - 5, 0))
	}
	a.log.debug('Using OAuth API with ${kind} credentials (client-id ${hidden})')

	token := x.config('refresh-token')
	if token.is_none() || token == v('cache') {
		a.refresh_token = x.cache('reddit._refresh_token_cache-#${client_id}', refresh_token_cache,
			mem: false
		)!
	} else {
		a.refresh_token = token
	}

	if !a.refresh_token.truthy() {
		// allow downloading from quarantined subreddits (#2180)
		x.cookies.set('_options', '%7B%22pref_quarantine_optin%22%3A%20true%7D', x.cookies_domain)
	}
	return a
}

// refresh_token_cache has the token that `gallery-dl oauth:reddit` got.
fn refresh_token_cache() !Value {
	return value.none_
}

// submission fetches the (submission, comments) tuple for a submission id.
fn (mut a RedditAPI) submission(submission_id string) !Entry {
	endpoint := '/comments/' + submission_id + '/.json'
	link_id := if a.morecomments { 't3_' + submission_id } else { '' }
	data := a.call(endpoint, dict({
		'limit': v(a.comments)
	}))!.iter()!
	if data.len != 2 {
		return value.new_error('ValueError', if data.len > 2 {
			'too many values to unpack (expected 2)'
		} else {
			'not enough values to unpack (expected 2, got ${data.len})'
		})
	}
	submission := data[0].at('data', 'children')!.idx(0)!.at('data')!
	if a.comments == 0 {
		return Entry{
			submission: submission
		}
	}
	comments := data[1]
	return Entry{
		submission: submission
		comments:   Comments{
			generator: fn [mut a, comments, link_id] (emit Emit) ! {
				a.flatten(comments, link_id, emit)!
			}
		}
	}
}

// submissions_subreddit collects all (submission, comments) tuples of a subreddit.
fn (mut a RedditAPI) submissions_subreddit(subreddit string, params Value, emit EmitEntry) ! {
	a.pagination(subreddit + '/.json', params, emit)!
}

// submissions_user collects all (submission, comments) tuples posted by a user.
fn (mut a RedditAPI) submissions_user(username string, params Value, emit EmitEntry) ! {
	a.pagination('/user/${username}/.json', params, emit)!
}

// morechildren loads additional comments from a submission.
fn (mut a RedditAPI) morechildren(link_id string, ids []string, emit Emit) ! {
	mut children := ids.clone()
	params := dict({
		'link_id':  v(link_id)
		'api_type': v('json')
	})
	mut index := 0
	mut done := false
	for !done {
		if children.len - index < 100 {
			done = true
		}
		params.set('children', children#[index..index + 100].join(','))
		index += 100

		data := a.call('/api/morechildren', params)!.at('json')!
		for thing in data.at('data', 'things')!.iter()! {
			if thing.at('kind')! == v('more') {
				children << thing.at('data')!.get('children').strings()
			} else {
				emit(thing.at('data')!)!
			}
		}
	}
}

fn (mut a RedditAPI) user_about(username string) !Value {
	return a.call('/user/${username}/about.json', new_dict())!.at('data')!
}

// authenticate authenticates the application by requesting an access token.
fn (mut a RedditAPI) authenticate() ! {
	if !a.oauth {
		return
	}
	key := 'reddit._authenticate_impl-${a.refresh_token}'
	token := a.extractor.cache(key, fn [mut a] () !Value {
		return v(a.authenticate_impl()!)
	}, exp: 3600, mem: false)!
	a.headers.set('Authorization', token.str())
}

// authenticate_impl is the actual authenticate implementation.
fn (mut a RedditAPI) authenticate_impl() !string {
	url := 'https://www.reddit.com/api/v1/access_token'
	a.headers.set_none('Authorization')

	mut data := new_dict()
	if a.refresh_token.truthy() {
		a.log.info('Refreshing private access token')
		data.set('grant_type', 'refresh_token')
		data.set('refresh_token', a.refresh_token)
	} else {
		a.log.info('Requesting public access token')
		data.set('grant_type', 'https://oauth.reddit.com/grants/installed_client')
		data.set('device_id', 'DO_NOT_TRACK_THIS_DEVICE')
	}

	response := a.extractor.request(url,
		method:  'POST'
		headers: a.headers
		data:    data
		auth:    http.new_basic_auth(a.client_id.str(), '')
		fatal:   .no
	)!
	data = response.json()!

	if response.status != 200 {
		a.log.debug('Server response: ${data}')
		return exception.authentication('"${data.get('error')}: ${data.get('message')}"')
	}
	return 'Bearer ' + data.at('access_token')!.to_str()!
}

fn (mut a RedditAPI) call(endpoint string, params Value) !Value {
	url := a.root + endpoint
	params.set('raw_json', '1')

	for {
		a.authenticate()!
		response := a.extractor.request(url,
			params:  params
			headers: a.headers
			fatal:   .none_
		)!

		remaining := response.headers.get_or('x-ratelimit-remaining', '')
		if remaining != '' && v(remaining).to_f64()! < 2 {
			a.log.warning('API rate limit exceeded')
			if a.warn_429 && a.client_id == v(default_client_id) {
				a.log.info('Register your own OAuth application and use its credentials to prevent this error: https://gdl-org.github.io/docs/configuration.html#extractor-reddit-client-id-user-agent')
			}
			a.warn_429 = false
			reset := response.headers.get('x-ratelimit-reset') or {
				return value.new_error('KeyError', "'x-ratelimit-reset'")
			}
			// `until` is for '0', which is a time to wait, too
			a.extractor.wait(seconds: v(reset).to_f64()!, until: v(dt.time()))!
			continue
		}

		data := response.json() or {
			html := response.text()
			msg := text.extr(html, '-content-strong">', '</div>')
			return exception.abort(text.remove_html(if msg != '' { '"${msg}"' } else { html }))
		}

		if data.contains('error') {
			code := data.at('error')!
			if code == v(403) {
				return exception.authorization()
			}
			if code == v(404) {
				return exception.not_found(a.extractor.subcategory)
			}
			a.log.debug(data.str())
			message := data.get('message')
			return exception.abort(if message.truthy() { message.str() } else { '' })
		}
		return data
	}
	return value.none_
}

fn (mut a RedditAPI) pagination(endpoint string, params Value, emit EmitEntry) ! {
	inf := v('inf').to_f64()!
	id_min := a.parse_id('id-min', v(0))!
	mut id_max := a.parse_id('id-max', v(inf))!
	if id_max == v(2147483647) {
		a.log.debug('Ignoring \'id-max\' setting "zik0zj"')
		id_max = v(inf)
	}
	date_min, date_max := a.extractor.get_date_min_max(v(0), v(i64(253402210800)))

	limit := a.extractor.config('limit')
	if limit.truthy() {
		params.set('limit', limit)
	}

	for {
		data := a.call(endpoint, params)!.at('data')!

		for child in data.at('children')!.iter()! {
			kind := child.at('kind')!
			post := child.at('data')!

			date := post.at('created_utc')!
			if date_min.compare(date)! > 0 || date.compare(date_max)! > 0 {
				continue
			}
			id := util.b36decode(post.at('id')!.str())!
			if id_min.compare(id)! > 0 || id.compare(id_max)! > 0 {
				continue
			}

			if kind == v('t3') {
				if post.at('num_comments')!.truthy() && a.comments != 0 {
					entry := a.submission(post.at('id')!.str()) or {
						if exception.is_a(err, .authorization) {
							continue
						}
						return err
					}
					emit(entry)!
				} else {
					emit(Entry{
						submission: post
					})!
				}
			} else if kind == v('t1') && a.comments != 0 {
				emit(Entry{
					comments: Comments{
						list: [post]
					}
				})!
			}
		}

		after := data.at('after')!
		if !after.truthy() {
			return
		}
		params.set('after', after)
	}
}

// flatten emits the comments of a tree, level by level, and then those of its `more` stubs if there
// is a link_id.
fn (mut a RedditAPI) flatten(comments Value, link_id string, emit Emit) ! {
	mut extra := []string{}
	mut queue := comments.at('data', 'children')!.iter()!.clone()
	for i := 0; i < queue.len; i++ {
		if queue[i].at('kind')! == v('more') {
			if link_id != '' {
				extra << queue[i].at('data', 'children')!.strings()
			}
			continue
		}
		comment := queue[i].at('data')!
		emit(comment)!
		replies := comment.at('replies')!
		if replies.truthy() {
			queue << replies.at('data', 'children')!.iter()!
		}
	}
	if link_id != '' && extra.len > 0 {
		a.morechildren(link_id, extra, emit)!
	}
}

fn (mut a RedditAPI) parse_id(key string, default Value) !Value {
	sid := a.extractor.config(key)
	if !sid.truthy() {
		return default
	}
	_, _, id := text.rpartition(sid.as_str('rpartition')!, '_')
	return util.b36decode(id.to_lower())!
}
