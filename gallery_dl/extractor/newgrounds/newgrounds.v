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
import gallery_dl.extractor { Class, Site }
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
	// metadata returns general metadata, or None.
	metadata() !Value
}

fn (mut x Newgrounds) newgrounds() &Newgrounds {
	return unsafe { &x }
}

fn (mut x Newgrounds) setup() ! {
	x.user = x.group(0)
	x.user_root = 'https://${x.user}.newgrounds.com'
}

fn (mut x Newgrounds) init() ! {
	x.flash = x.config('flash', v(true)).truthy()

	fmt := x.config('format')
	if !fmt.truthy() || fmt == v('original') {
		x.formats = [v('mp4'), v('webm'), v('m4v'), v('mov'), v('mkv'), v(1080), v(720), v(360)]
	} else if fmt.is_list() {
		x.formats = fmt.arr()
	} else {
		x.limit = if fmt.is_int() || fmt.is_bool() {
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
	metadata := s.metadata()!

	s.posts(fn [mut x, metadata] (post_url Value) ! {
		x.post_files(post_url.str(), metadata)!
	})!
}

// post_files sends the files of a post.
fn (mut x Newgrounds) post_files(post_url string, metadata Value) ! {
	post := x.extract_post(post_url) or {
		x.log.traceback(err)
		new_dict()
	}

	mut url := post.get('url').or_(v('')).str()
	if url != '' {
		if metadata.truthy() {
			post.update(metadata)
		}
		x.yield_directory(post)!
		post.set('num', 0)
		x.yield_url(url, text.nameext_from_url(url, post))!

		if post.has('_multi') {
			for data in post.at('_multi')!.iter()! {
				next_index(post)!
				post.update(data)
				url = data.at('image')!.str()

				text.nameext_from_url(url, post)
				x.yield_url(url, post)!

				if post.has('_fallback') {
					post.delete('_fallback')
				}
			}
		}

		for comment_url in re.re(r'(?:<img |data-smartload-)src="([^"]+)').findall(post.at('_comment')!.str()) {
			next_index(post)!
			url = text.ensure_http_scheme(comment_url)
			text.nameext_from_url(url, post)
			x.yield_url(url, post)!
		}
	} else {
		x.status |= 1
		x.log.warning("Unable to get download URL for '${post_url}'")
	}
}

fn next_index(post Value) ! {
	num := post.at('num')!.int() + 1
	post.set('num', num)
	post.set('_index', '${post.at('index')!}_${num:02}')
}

fn (mut x Newgrounds) posts(emit Emit) ! {
	x.pagination(x.cls.subcategory, x.group(1), emit)!
}

fn (mut x Newgrounds) metadata() !Value {
	return value.none_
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

	page := response.text()
	headers := {
		'Accept':           'application/json, text/javascript, */*; q=0.01'
		'Content-Type':     'application/x-www-form-urlencoded; charset=UTF-8'
		'X-Requested-With': 'XMLHttpRequest'
		'Origin':           x.root
		'Referer':          url
	}
	data := dict({
		'_token':   v(text.extr(page, 'name="_token" value="', '"'))
		'remember': v('1')
		'identity': v(username)
		'password': v(password.str())
	})

	response = x.request(url, method: 'POST', headers: headers, data: data) or {
		return exception.authentication()
	}

	return extractor.cookie_dict(response.cookies)
}

fn (mut x Newgrounds) extract_post(post_url string) !Value {
	mut url := post_url
	is_art := post_url.contains('/art/view/')
	is_audio := !is_art && post_url.contains('/audio/listen/')
	if !is_art && !is_audio && x.flash {
		url += '/format/flash'
	}

	response := x.request(url, fatal: .no)!
	page := response.text()

	if pos := page.index('id="adults_only"') {
		msg, end := text.extract(page, 'class="highlight">', '<', pos)
		x.log.warning('"' + if end == pos { 'None' } else { msg } + '"')
		return new_dict()
	}

	if response.status >= 400 {
		return new_dict()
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
		data.set('url', extr.get('<a href="', '"'))
	}

	file_url := data.at('url')!.str()
	index := file_url.all_after_last('/').all_before('_')
	data.set('index', text.parse_int(index))
	data.set('_index', index)

	image_data := extr.get('let imageData =', '\n];')
	if image_data != '' {
		data.set('_multi', extract_images_multi(image_data))
	} else {
		art_images := extr.get('<div class="art-images', '\n\t\t</div>')
		if art_images != '' {
			data.set('_multi', extract_images_art(art_images, file_url))
		}
	}

	return data
}

// extract_images_multi is a generator: data that is not valid is an error after the first image.
fn extract_images_multi(html string) Value {
	mut images := []Value{}
	mut num := 0
	return value.iterator('generator', fn [html, mut images, mut num] () !Value {
		if num == 0 {
			images = util.json_loads(html + ']')!.arr()
		}
		num++
		return images[num] or { return value.stop_iteration() }
	})
}

fn extract_images_art(html string, file_url string) []Value {
	ext := text.ext_from_url(file_url)
	mut images := []Value{}
	for src in text.extract_iter(html, 'data-smartload-src="', '"') {
		url := text.ensure_http_scheme(src).replace_once('/medium_views/', '/images/')
		if text.ext_from_url(url) == 'webp' {
			mut fallback :=
				['jpg', 'png', 'gif'].filter(it != ext).map(url.replace('.webp', '.' + it))
			fallback << url
			images << dict({
				'image':     v(url.replace('.webp', '.' + ext))
				'_fallback': v(fallback)
			})
		} else {
			images << dict({
				'image': v(url)
			})
		}
	}
	return images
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
		'type':        v('audio')
		'_type':       v('a')
		'date':        v(dt.parse_iso(extr.get('itemprop="datePublished" content="', '"')))
		'url':         v(extr.get('{"url":"', '"').replace('\\/', '/'))
		'index':       v(text.parse_int(index))
		'_index':      v(index)
		'rating':      v('')
	})
}

fn (mut x Newgrounds) extract_media_data(mut extr text.ExtractFrom, url string) !Value {
	index := index_of(url)!
	title := extr.get('"og:title" content="', '"')
	mut type_ := extr.get('og:type" content="', '"')
	mut descr := extr.get('"og:description" content="', '"')
	mut src := extr.get('{"url":"', '"')
	mut formats := value.tuple([])
	mut date := dt.none_

	if src != '' {
		src = src.replace('\\/', '/')
		type_ = extr.get(',"description":"', '"')
		date = dt.parse_iso(extr.get('itemprop="datePublished" content="', '"'))
		if type_ != '' {
			type_ = text.lower(type_.all_after_last(' '))
		} else {
			type_ = if text.ext_from_url(url) == 'swf' { 'flash' } else { 'game' }
		}
	} else {
		sources := x.request_json(x.root + '/portal/video/' + index,
			headers: {
				'Accept':           'application/json, text/javascript, */*; q=0.01'
				'X-Requested-With': 'XMLHttpRequest'
			}
		)!.at('sources')!
		formats = if limit := x.limit {
			video_formats_limit(sources, limit)!
		} else {
			x.video_formats(sources)!
		}
		first := formats.next() or {
			value.stopped(err)!
			v('')
		}
		src = first.as_str('rpartition')!
		date = dt.parse_ts(src.all_after_last('?'))
		type_ = 'movie'
	}

	if descr == '' {
		descr = extr.get('itemprop="description" content="', '"')
	}
	return dict({
		'title':       v(text.unescape(title))
		'url':         v(src)
		'date':        v(date)
		'type':        v(type_)
		'_type':       v('')
		'description': v(text.unescape(descr))
		'rating':      v(extr.get('class="rated-', '"'))
		'index':       v(text.parse_int(index))
		'_index':      v(index)
		'_fallback':   formats
	})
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
	if fmt.is_int() || fmt.is_bool() {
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

fn (mut x NewgroundsSearch) metadata() !Value {
	return dict({
		'search_tags': x.query.get_or('terms', '')
	})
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
