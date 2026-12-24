// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.newgrounds.com/
module newgrounds

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?newgrounds\.com'

// site is what the classes have in common.
const site = Class{
	category:         'newgrounds'
	directory_fmt:    ['{category}', '{artist[:10]:J, }']
	filename_fmt:     '{category}_{_index}_{title}.{extension}'
	archive_fmt:      '{_type}{_index}'
	root:             'https://www.newgrounds.com'
	cookies_domain:   '.newgrounds.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'NewgroundsImageExtractor'
		subcategory: 'image'
		pattern:     r'(?:https?://)?(?:(?:www\.)?newgrounds\.com/art/view/([^/?#]+)/[^/?#]+|art\.ngfiles\.com/images/\d+/\d+_([^_]+)_([^.]+))'
		example:     'https://www.newgrounds.com/art/view/USER/TITLE'
		new:         fn () Site {
			return &NewgroundsImage{}
		}
	},
	Class{
		...site
		name:        'NewgroundsMediaExtractor'
		subcategory: 'media'
		pattern:     base_pattern + r'(/(?:portal/view|audio/listen)/\d+)'
		example:     'https://www.newgrounds.com/portal/view/12345'
		new:         fn () Site {
			return &NewgroundsMedia{}
		}
	},
	Class{
		...site
		name:        'NewgroundsArtExtractor'
		subcategory: 'art'
		pattern:     r'(?:https?://)?([\w-]+)\.newgrounds\.com/art(?:(?:/page/|/?\?page=)(\d+))?/?$'
		example:     'https://USER.newgrounds.com/art'
		new:         fn () Site {
			return &NewgroundsKind{}
		}
	},
	Class{
		...site
		name:        'NewgroundsAudioExtractor'
		subcategory: 'audio'
		pattern:     r'(?:https?://)?([\w-]+)\.newgrounds\.com/audio(?:(?:/page/|/?\?page=)(\d+))?/?$'
		example:     'https://USER.newgrounds.com/audio'
		new:         fn () Site {
			return &NewgroundsKind{}
		}
	},
	Class{
		...site
		name:        'NewgroundsMoviesExtractor'
		subcategory: 'movies'
		pattern:     r'(?:https?://)?([\w-]+)\.newgrounds\.com/movies(?:(?:/page/|/?\?page=)(\d+))?/?$'
		example:     'https://USER.newgrounds.com/movies'
		new:         fn () Site {
			return &NewgroundsKind{}
		}
	},
	Class{
		...site
		name:        'NewgroundsGamesExtractor'
		subcategory: 'games'
		pattern:     r'(?:https?://)?([\w-]+)\.newgrounds\.com/games(?:(?:/page/|/?\?page=)(\d+))?/?$'
		example:     'https://USER.newgrounds.com/games'
		new:         fn () Site {
			return &NewgroundsKind{}
		}
	},
	Class{
		...site
		name:           'NewgroundsUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        r'(?:https?://)?([\w-]+)\.newgrounds\.com/?$'
		example:        'https://USER.newgrounds.com'
		new:            fn () Site {
			return &NewgroundsUser{}
		}
	},
	Class{
		...site
		name:          'NewgroundsFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{user}', 'Favorites']
		pattern:       r'(?:https?://)?([\w-]+)\.newgrounds\.com/favorites(?!/following)(?:/(art|audio|movies)(?:(?:/page/|/?\?page=)(\d+))?)?'
		example:       'https://USER.newgrounds.com/favorites'
		new:           fn () Site {
			return &NewgroundsFavorite{}
		}
	},
	Class{
		...site
		name:          'NewgroundsFollowingExtractor'
		subcategory:   'following'
		directory_fmt: ['{category}', '{user}', 'Favorites']
		pattern:       r'(?:https?://)?([\w-]+)\.newgrounds\.com/favorites/(following)(?:(?:/page/|/?\?page=)(\d+))?'
		example:       'https://USER.newgrounds.com/favorites/following'
		new:           fn () Site {
			return &NewgroundsFollowing{}
		}
	},
	Class{
		...site
		name:          'NewgroundsSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'search', '{search_tags}']
		pattern:       base_pattern + r'/search/conduct/([^/?#]+)/?\?([^#]+)'
		example:       'https://www.newgrounds.com/search/conduct/art?terms=QUERY'
		new:           fn () Site {
			return &NewgroundsSearch{}
		}
	},
]

const cookies_names = ['ng_session']

// Newgrounds is the base of the newgrounds extractors.
struct Newgrounds {
	extractor.Extractor
mut:
	user      string
	user_root string
	flash     bool
	formats   []Value // the names and heights of the formats to try
	limit     ?i64    // the largest height, instead of `formats`
}

// NewgroundsSite is a site whose items() is post_items().
interface NewgroundsSite {
	Site
mut:
	newgrounds() &Newgrounds
	// posts emits the URLs of all relevant post pages.
	posts(emit Emit) !
}

fn (mut x Newgrounds) newgrounds() &Newgrounds {
	return unsafe { &x }
}

fn (mut x Newgrounds) setup() ! {
	x.user = x.group(0)
	x.user_root = 'https://${x.user}.newgrounds.com'
}

fn (mut x Newgrounds) init() ! {
	x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {
		return x.checked_request(url, a)!
	}

	x.flash = x.config('flash', v(true)).truthy()

	fmt := x.config('format')
	if !fmt.truthy() || fmt == v('original') {
		x.formats = [v('mp4'), v('webm'), v('m4v'), v('mov'), v('mkv'), v(1080), v(720), v(360)]
	} else if fmt.is_list() {
		x.formats = fmt.arr()
	} else {
		x.limit = if fmt.is_int() && !fmt.is_bool() {
			fmt.int()
		} else {
			text.parse_int(fmt.as_str('rstrip')!.trim_right('p'))
		}
	}
}

// post_items is NewgroundsExtractor.items().
fn post_items(mut s NewgroundsSite) ! {
	mut x := s.newgrounds()
	x.login()!
	s.posts(fn [mut x] (post_url Value) ! {
		x.post_files(post_url.str())!
	})!
}

// post_files sends the files of a post.
fn (mut x Newgrounds) post_files(post_url string) ! {
	post := x.extract_post(post_url) or {
		if exception.is_a(err, .control) {
			return err
		}
		x.log.traceback(err)
		value.none_
	}
	if !post.is_none() {
		x.yield_directory(post)!
	}

	file_url := post.get('url')
	if file_url.truthy() {
		mut url := file_url.str()
		post.set('num', 0)
		x.yield_url(url, text.nameext_from_url(url, post))!

		for data in post.get('_multi').arr() {
			next_index(post)!
			post.update(data)
			url = data.at('image')!.str()

			text.nameext_from_url(url, post)
			x.yield_url(url, post)!

			if post.has('_fallback') {
				post.delete('_fallback')
			}
		}

		for comment_url in re.re(r'(?:<img |data-smartload-)src="([^"]+)').findall(post.at('_comment')!.str()) {
			next_index(post)!
			url = text.ensure_http_scheme(comment_url)
			text.nameext_from_url(url, post)
			x.yield_url(url, post)!
		}
	} else if file_url != v(false) {
		x.status |= 1
		x.log.warning("Unable to get download URL for '${post_url}'")
	}
}

fn next_index(post Value) ! {
	num := post.at('num')!.int() + 1
	post.set('num', num)
	post.set('_index', '${post.at('index')!}_${num:02}')
}

// checked_request is request() of upstream's class.
fn (mut x Newgrounds) checked_request(url string, a RequestArgs) !&http.Response {
	return x.base_request(url, RequestArgs{ ...a, fatal: .yes }) or {
		exc := exception.get(err) or { return err }
		if !exc.kind.is_a(.http) {
			return err
		}
		if exc.status == 403 {
			content := exc.response.content()!
			if content#[..200].bytestr().contains('<title>NG Guard</title>') {
				return exception.abort("'NG Guard' challenge. Visit ${x.root}/ in a browser to bypass it")
			}
		}
		if a.fatal in [.yes, .never] {
			return err
		}
		if isnil(exc.response) {
			// upstream returns None, whose attributes nobody can use
			return value.new_error('AttributeError', "'NoneType' object has no attribute 'text'")
		}
		return exc.response
	}
}

fn (mut x Newgrounds) posts(emit Emit) ! {
	x.pagination(x.cls.subcategory, x.group(1), emit)!
}

fn (mut x Newgrounds) login() ! {
	if x.cookies_check(cookies_names) {
		return
	}

	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('newgrounds._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password)!
		},
			exp: 365 * 86400
			mem: false
		)!)
	}
}

fn (mut x Newgrounds) login_impl(username string, password util.Secret) !Value {
	x.log.info('Logging in as ${username}')

	url := x.root + '/login'
	mut response := x.request(url)!
	if response.history.len > 0 && response.url.ends_with('/social') {
		return extractor.cookie_jar(x.cookies)
	}

	token := text.unescape(text.extr(response.text(), 'name="_token" value="', '"'))
	headers := {
		'Accept':           'application/json, text/javascript, */*; q=0.01'
		'X-CSRF-TOKEN':     token
		'X-Requested-With': 'XMLHttpRequest'
		'Content-Type':     'application/x-www-form-urlencoded; charset=UTF-8'
		'Origin':           x.root
		'Referer':          url
	}

	mut data := new_dict()
	response, data = x.login_request(url, headers, dict({
		'_token':   v(token)
		'remember': v('1')
		'identity': v(username)
		'password': v(password.str())
	}))!

	if data.get('two_factor').truthy() {
		x.log.info("A one-time login code was sent to '>${data.get('obfuscated_email')}', please enter it below:")
		response, _ = x.login_request(x.root + '/login/two-factor', headers, dict({
			'_token':        v(token)
			'code':          x.input_value('Email Confirmation Code: ')!
			'codehint':      v('______')
			'recovery_code': v('')
		}))!
	}

	return extractor.cookie_dict(response.cookies)
}

fn (mut x Newgrounds) login_request(url string, headers map[string]string, body Value) !(&http.Response, Value) {
	response := x.request(url, method: 'POST', headers: headers, data: body, fatal: .no)!
	data := util.json_loads(response.text())!
	if response.status >= 400 {
		msg := data.get('message')
		return exception.authentication(if msg.truthy() { '"${msg}"' } else { '' })
	}
	return response, data
}

fn (mut x Newgrounds) extract_post(post_url string) !Value {
	mut url := post_url
	is_art := post_url.contains('/art/view/')
	is_audio := !is_art && post_url.contains('/audio/listen/')
	if !is_art && !is_audio && x.flash {
		url += '/format/flash'
	}

	mut response := x.request(url, fatal: .no)!
	page := response.text()

	if pos := page.index('<h1 id="filter-title"') {
		msg := text.strip(text.rextr(page, '">', '<', pos: pos))
		x.log.warning('"${msg}"')
	}

	if response.status >= 400 {
		if !page.contains('<title>Content Filtered</title>') {
			return new_dict()
		}
		x.log.debug('"Content Filtered" response')

		x.request(x.root + '/age-verification/ignore-filter',
			method:  'POST'
			headers: {
				'X-CSRF-TOKEN': text.extr(page, 'name="csrf-token" content="', '"')
			}
			data:    v({
				'url': url
			})
			fatal:   .no
		) or {
			// upstream does not use this response, so that it can be None
			if value.error_name(err) != 'AttributeError' {
				return err
			}
		}

		response = x.request(url, fatal: .no)!
		if response.history.len > 0 && response.url.contains('/login') {
			x.log.warning("Redirected to 'login' page (${response.url})")
			return new_dict()
		}
		// upstream goes on with the text of the first response
	}

	mut extr := text.extract_from(page)
	data := if is_art {
		x.extract_image_data(mut extr)!
	} else if is_audio {
		x.extract_audio_data(mut extr, post_url)!
	} else {
		x.extract_media_data(mut extr, post_url)!
	}

	_, _, author_comments := text.partition(extr.get('id="author_comments"', '</div>'), '>')
	comment := text.strip(author_comments)
	data.set('comment_html', comment)
	data.set('_comment', comment)
	data.set('comment', text.unescape(text.remove_html(comment.replace('<p><br></p>', '\n\n').replace('<br>',
		'\n'),
		repl: ''
		sep:  ''
	)))
	data.set('favorites', text.parse_int(extr.get('id="faves_load">', '<').replace(',', '')))
	data.set('score', text.parse_float(extr.get('id="score_number">', '<')))
	mut tags := text.split_html(extr.get('<dd class="tags">', '</dd>')).filter(!it.contains('(function('))
	artist :=
		text.extract_iter(page, '<div class="item-user">', '>').map(text.extr(it, '//', '.'))

	tags.sort()
	data.set('tags', tags)
	data.set('artist', artist)
	data.set('user', if x.user != '' {
		x.user
	} else {
		artist[0] or { return value.new_error('IndexError', 'list index out of range') }
	})
	data.set('slug', post_url.all_after_last('/'))
	data.set('post_url', post_url)
	return data
}

fn (mut x Newgrounds) extract_image_data(mut extr text.ExtractFrom) !Value {
	mut full :=
		text.extract_from(util.json_loads(extr.get('"full_image_text":', '});'))!.as_str('index')!)
	data := dict({
		'title':       v(text.unescape(extr.get('"og:title" content="', '"')))
		'description': v(text.unescape(extr.get(':description" content="', '"')))
		'type':        v('art')
		'_type':       v('i')
		'date':        v(dt.parse_iso(extr.get('itemprop="datePublished" content="', '"')))
		'rating':      v(extr.get('class="rated-', '"'))
		'url':         v(full.get('src="', '"'))
		'width':       v(text.parse_int(full.get('width="', '"')))
		'height':      v(text.parse_int(full.get('height="', '"')))
	})

	if !data.at('url')!.truthy() {
		data.set('url', extr.get('art-item-container"><a href="', '"'))
	}

	file_url := data.at('url')!.str()
	index := file_url.all_after_last('/').all_before('_')
	data.set('index', text.parse_int(index))
	data.set('_index', index)

	mut multi := []Value{}
	image_data := extr.get('let imageData =', '\n];')
	if image_data != '' {
		multi = extract_images_multi(image_data)!
	} else {
		art_images := extr.get('<div class="art-images', '\n        </div>')
		if art_images == '' {
			// single image post
			return data
		}
		multi = extract_images_art(art_images)
	}

	// multi image post
	mut ext := text.ext_from_url(file_url)
	if ext == 'webp' {
		ext = 'jpg'
	}
	for img in multi {
		image := img.at('image')!.str()
		if text.ext_from_url(image) == 'webp' {
			mut fallback :=
				['jpg', 'png', 'gif'].filter(it != ext).map(image.replace('.webp', '.' + it))
			fallback << image
			img.set('image', image.replace('.webp', '.' + ext))
			img.set('_fallback', fallback)
		}
	}
	data.set('_multi', multi)
	return data
}

fn extract_images_multi(html string) ![]Value {
	images := util.json_loads(html + ']')!
	images.pop_idx(0) or {
		return value.new_error('IndexError', 'list assignment index out of range')
	}
	return images.arr()
}

fn extract_images_art(html string) []Value {
	return text.extract_iter(html, 'data-smartload-src="', '"').map(dict({
		'image': v(text.ensure_http_scheme(it.replace_once('/medium_views/', '/images/')))
	}))
}

// index_of is the number in the path of a post.
fn index_of(url string) !string {
	return url.split('/')[5] or { return value.new_error('IndexError', 'list index out of range') }
}

fn (mut x Newgrounds) extract_audio_data(mut extr text.ExtractFrom, url string) !Value {
	index := index_of(url)!
	return dict({
		'title':       v(text.unescape(extr.get('"og:title" content="', '"')))
		'description': v(text.unescape(extr.get(':description" content="', '"')))
		'url':         v(text.unescape(extr.get('ty="og:audio" content="', '"')))
		'type':        v('audio')
		'_type':       v('a')
		'date':        v(dt.parse_iso(extr.get('itemprop="datePublished" content="', '"')))
		'index':       v(text.parse_int(index))
		'_index':      v(index)
		'rating':      v('')
	})
}

fn (mut x Newgrounds) extract_media_data(mut extr text.ExtractFrom, url string) !Value {
	index := index_of(url)!

	title := extr.get('"og:title" content="', '"')
	mut date := dt.parse_iso(extr.get('itemprop="datePublished" content="', '"'))
	descr := extr.get('itemprop="description" content="', '"')
	mut type_ := extr.get('itemprop="applicationCategory" content="', '"')
	rating := extr.get('class="rated-', '"')
	mut formats := value.tuple([])
	mut src := v(if x.flash { extr.get('swf: "', '"') } else { '' })

	if src.truthy() {
		src = v(src.s.replace('\\/', '/'))
		type_ = if type_ != '' { text.lower(type_) } else { 'flash' }
	} else if extr.get('"iframe-embed-box', '");') != '' {
		x.log.info('${index}: HTML5 game, not downloadable')
		src = v(false)
		type_ = 'game (html5)'
	} else {
		data := x.request_json('${x.root}/portal/video/${index}',
			headers: {
				'Accept':           'application/json, text/javascript, */*; q=0.01'
				'X-Requested-With': 'XMLHttpRequest'
			}
		)!
		formats, src = x.video_sources(data) or {
			failure := data.get('error')
			if failure.truthy() {
				x.log.warning('${index}: ${failure.get('msg')}')
			}
			v(''), v('')
		}
		ts := src.as_str('rpartition')!.all_after_last('?')
		if ts != '' {
			date = dt.parse_ts(ts)
		}
		type_ = 'movie'
	}

	return dict({
		'title':       v(text.unescape(title))
		'url':         src
		'date':        v(date)
		'type':        v(type_)
		'_type':       v('')
		'description': v(text.unescape(descr))
		'rating':      v(rating)
		'index':       v(text.parse_int(index))
		'_index':      v(index)
		'_fallback':   formats
	})
}

// video_sources has the URLs of a video's formats, and the first one of them.
fn (x &Newgrounds) video_sources(data Value) !(Value, Value) {
	sources := data.at('sources')!
	formats := if limit := x.limit {
		video_formats_limit(sources, limit)!
	} else {
		x.video_formats(sources)!
	}
	src := formats.next() or {
		value.stopped(err)!
		v('')
	}
	return formats, src
}

// source_url is source[0]["src"].
fn source_url(source Value) !Value {
	return source.idx(0)!.at('src')!
}

// video_formats is a generator with the URLs of the formats in the 'format' option.
fn (x &Newgrounds) video_formats(sources Value) !Value {
	src := source_url(sources.at('360p')!)!
	formats := x.formats.clone()
	log := x.log

	mut num := 0
	return value.iterator('generator', fn [sources, src, formats, log, mut num] () !Value {
		for num < formats.len {
			fmt := formats[num]
			num++
			url := video_format(sources, src, fmt) or {
				log.debug("Video format '${fmt}' not available (${exception.name(err)}: ${err.msg()})")
				continue
			}
			return url
		}
		return value.stop_iteration()
	})
}

fn video_format(sources Value, src Value, fmt Value) !Value {
	if fmt.is_int() {
		return source_url(sources.at('${fmt}p')!)!
	} else if fmt.is_str() && sources.has(fmt.s) {
		return source_url(sources.at(fmt.s)!)!
	} else {
		return v(re.re(r'\.360p\.\w+').sub('.' + fmt.to_str()!, src.to_str()!, 1))
	}
}

// video_formats_limit is a generator with the URLs of the formats up to a height, the largest first.
fn video_formats_limit(sources Value, limit i64) !Value {
	mut found := []Value{}
	for fmt, src in sources.items() {
		width := text.parse_int(fmt.trim_right('p'))
		if width <= limit {
			found << value.tuple([v(width), src])
		}
	}

	formats := expr.sort_values(found, value.none_, true)!
	mut num := 0
	return value.iterator('generator', fn [formats, mut num] () !Value {
		num++
		fmt := formats[num - 1] or { return value.stop_iteration() }
		return source_url(fmt.idx(1)!)!
	})
}

fn (mut x Newgrounds) pagination(kind string, pnum string, emit Emit) ! {
	url := '${x.user_root}/${kind}'
	mut page := text.parse_int(pnum, 1)
	headers := {
		'Referer':          url
		'X-Requested-With': 'XMLHttpRequest'
	}

	for {
		params := dict({
			'page':          v(page)
			'isAjaxRequest': v('1')
		})
		response := x.request(url, params: params, headers: headers, fatal: .no)!
		data := response.json() or { return }
		if !data.truthy() {
			return
		}
		if data.has('errors') {
			return exception.abort(data.at('errors')!.iter()!.map(text.unescape(it.str())).join(', '))
		}

		years := data.get('items')
		if !years.truthy() {
			return
		}
		if !years.is_dict() {
			return value.new_error('AttributeError', "'${years.type_name()}' object has no attribute 'items'")
		}

		for _, items in years.items() {
			for item in items.iter()! {
				page_url := text.extr(item.str(), 'href="', '"')
				if page_url == '' {
					return value.new_error('IndexError', 'string index out of range')
				}
				emit(v(if page_url[0] == `/` { x.root + page_url } else { page_url }))!
			}
		}

		more := data.get('load_more')
		if !more.truthy() || more.len() < 8 {
			return
		}
		page++
	}
}

// NewgroundsImage is a single image from newgrounds.com.
struct NewgroundsImage {
	Newgrounds
mut:
	post_url string
}

fn (mut x NewgroundsImage) setup() ! {
	x.Newgrounds.setup()!
	if x.group(1) != '' {
		x.user = x.group(1)
		x.post_url = '${x.root}/art/view/${x.user}/${x.group(2)}'
	} else {
		m := x.cls.match_(x.url) or { return }
		x.post_url = text.ensure_http_scheme(m.group(0))
	}
}

fn (mut x NewgroundsImage) items() ! {
	post_items(mut x)!
}

fn (mut x NewgroundsImage) posts(emit Emit) ! {
	emit(v(x.post_url))!
}

// NewgroundsMedia is a media file from newgrounds.com.
struct NewgroundsMedia {
	Newgrounds
mut:
	post_url string
}

fn (mut x NewgroundsMedia) setup() ! {
	x.Newgrounds.setup()!
	x.user = ''
	x.post_url = x.root + x.group(0)
}

fn (mut x NewgroundsMedia) items() ! {
	post_items(mut x)!
}

fn (mut x NewgroundsMedia) posts(emit Emit) ! {
	emit(v(x.post_url))!
}

// NewgroundsKind has all images, audio submissions, movies or games of a newgrounds user: upstream's
// classes for them have only a subcategory, which is also the name of the page.
struct NewgroundsKind {
	Newgrounds
}

fn (mut x NewgroundsKind) items() ! {
	post_items(mut x)!
}

// NewgroundsUser is a newgrounds user profile.
struct NewgroundsUser {
	Newgrounds
}

fn (mut x NewgroundsUser) items() ! {
	base := x.user_root + '/'
	x.dispatch_extractors([
		['NewgroundsArtExtractor', base + 'art'],
		['NewgroundsAudioExtractor', base + 'audio'],
		['NewgroundsGamesExtractor', base + 'games'],
		['NewgroundsMoviesExtractor', base + 'movies'],
	], default: ['art'])!
}

// NewgroundsFavorite has posts favorited by a newgrounds user.
struct NewgroundsFavorite {
	Newgrounds
}

fn (mut x NewgroundsFavorite) items() ! {
	post_items(mut x)!
}

fn (mut x NewgroundsFavorite) posts(emit Emit) ! {
	root := x.root
	extract := fn [root] (page string) []string {
		return text.extract_iter(page, 'href="' + root, '"').map(root + it)
	}
	kind := x.group(1)
	if kind != '' {
		x.pagination_favorites(kind, x.group(2), extract, emit)!
		return
	}
	for k in ['art', 'audio', 'movies'] {
		x.pagination_favorites(k, '', extract, emit)!
	}
}

// pagination_favorites emits what `extract`, upstream's _extract_favorites(), finds on all pages.
fn (mut x Newgrounds) pagination_favorites(kind string, pnum string, extract fn (page string) []string, emit Emit) ! {
	url := '${x.user_root}/favorites/${kind}'
	mut page := text.parse_int(pnum, 1)
	headers := {
		'Referer':          url
		'X-Requested-With': 'XMLHttpRequest'
	}

	for {
		params := dict({
			'page':          v(page)
			'isAjaxRequest': v('1')
		})
		response := x.request(url, params: params, headers: headers)!
		if response.history.len > 0 {
			return
		}

		data := response.json()!
		favs := extract(data.get('component').or_(v('')).str())
		for fav in favs {
			emit(v(fav))!
		}

		if favs.len < 24 {
			return
		}
		page++
	}
}

// NewgroundsFollowing has a newgrounds user's favorited users.
struct NewgroundsFollowing {
	Newgrounds
}

fn (mut x NewgroundsFollowing) items() ! {
	data := dict({
		'_extractor': v('NewgroundsUserExtractor')
	})
	extract := fn (page string) []string {
		return text.extract_iter(page, 'class="item-user', '"><img').map(text.ensure_http_scheme(it.all_after_last('"')))
	}
	x.pagination_favorites(x.group(1), x.group(2), extract, fn [mut x, data] (url Value) ! {
		x.yield_queue(url.str(), data)!
	})!
}

// NewgroundsSearch has newgrounds.com search results.
struct NewgroundsSearch {
	Newgrounds
mut:
	path  string
	query Value
}

fn (mut x NewgroundsSearch) setup() ! {
	x.Newgrounds.setup()!
	x.path = x.group(0)
	x.query = text.parse_query(x.group(1))
}

fn (mut x NewgroundsSearch) items() ! {
	post_items(mut x)!
}

fn (mut x NewgroundsSearch) posts(emit Emit) ! {
	x.kwdict.set('search_tags', x.query.get_or('terms', ''))
	suitabilities := x.query.get('suitabilities')
	if suitabilities.truthy() {
		data := new_dict()
		for s in suitabilities.str().split(',') {
			data.set('view_suitability_' + s, 'on')
		}
		x.request(x.root + '/suitabilities', method: 'POST', data: data)!
	}
	x.pagination_search('/search/conduct/' + x.path, x.query, emit)!
}

fn (mut x NewgroundsSearch) pagination_search(path string, params Value, emit Emit) ! {
	url := x.root + path
	params.set('inner', '1')
	mut page := text.parse_int(params.get('page'), 1)
	params.set('page', page)
	headers := {
		'Accept':           'application/json, text/javascript, */*; q=0.01'
		'X-Requested-With': 'XMLHttpRequest'
	}

	for {
		data := x.request_json(url, params: params, headers: headers)!

		post_urls := text.extract_iter(data.at('content')!.str(), 'href="', '"')
		for post_url in post_urls {
			if !post_url.starts_with('/search/') {
				emit(v(post_url))!
			}
		}

		if post_urls.len == 0 {
			return
		}
		page++
		params.set('page', page)
	}
}
