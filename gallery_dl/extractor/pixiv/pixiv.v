// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.pixiv.net/
module pixiv

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.unicodedata
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.|touch\.)?ph?ixiv\.net'

// site is what the classes have in common.
const site = Class{
	category:       'pixiv'
	directory_fmt:  ['{category}', '{user[id]} {user[account]}']
	filename_fmt:   '{id}_p{num}.{extension}'
	archive_fmt:    '{id}{suffix}.{extension}'
	root:           'https://www.pixiv.net'
	cookies_domain: '.pixiv.net'
}

pub const classes = [
	Class{
		...site
		name:           'PixivUserExtractor'
		subcategory:    'user'
		cookies_domain: ''
		no_cookies:     true
		dispatch:       true
		pattern:        base_pattern + r'/(?:(?:en/)?u(?:sers)?/|member\.php\?id=|(?:mypage\.php)?#id=)(\d+)(?:$|[?#])'
		example:        'https://www.pixiv.net/en/users/12345'
		new:            fn () Site {
			return &PixivUser{}
		}
	},
	Class{
		...site
		name:        'PixivArtworksExtractor'
		subcategory: 'artworks'
		pattern:     base_pattern + r'/(?:(?:en/)?users/(\d+)/(?:artworks|illustrations|manga)(?:/([^/?#]+))?/?(?:$|[?#])|member_illust\.php\?id=(\d+)(?:&([^#]+))?)'
		example:     'https://www.pixiv.net/en/users/12345/artworks'
		new:         fn () Site {
			return &PixivArtworks{}
		}
	},
	Class{
		...site
		name:         'PixivAvatarExtractor'
		subcategory:  'avatar'
		filename_fmt: 'avatar{date:?_//%Y-%m-%d}.{extension}'
		archive_fmt:  'avatar_{user[id]}_{date}'
		pattern:      base_pattern + r'/(?:en/)?users/(\d+)/avatar'
		example:      'https://www.pixiv.net/en/users/12345/avatar'
		new:          fn () Site {
			return &PixivAvatar{}
		}
	},
	Class{
		...site
		name:         'PixivBackgroundExtractor'
		subcategory:  'background'
		filename_fmt: 'background{date:?_//%Y-%m-%d}.{extension}'
		archive_fmt:  'background_{user[id]}_{date}'
		pattern:      base_pattern + r'/(?:en/)?users/(\d+)/background'
		example:      'https://www.pixiv.net/en/users/12345/background'
		new:          fn () Site {
			return &PixivBackground{}
		}
	},
	Class{
		...site
		name:        'PixivMeExtractor'
		subcategory: 'me'
		pattern:     r'(?:https?://)?pixiv\.me/([^/?#]+)'
		example:     'https://pixiv.me/USER'
		new:         fn () Site {
			return &PixivMe{}
		}
	},
	Class{
		...site
		name:        'PixivWorkExtractor'
		subcategory: 'work'
		pattern:     r'(?:https?://)?(?:(?:www\.|touch\.)?ph?ixiv\.net/(?:(?:en/)?artworks/|member_illust\.php\?(?:[^&]+&)*illust_id=)(\d+)|(?:i(?:\d+\.pixiv|\.pximg)\.net/(?:(?:.*/)?img-[^/]+/img/\d{4}(?:/\d\d){5}|img\d+/img/[^/]+)|img\d*\.pixiv\.net/img/[^/]+|(?:www\.)?pixiv\.net/i)/(\d+))'
		example:     'https://www.pixiv.net/artworks/12345'
		new:         fn () Site {
			return &PixivWork{}
		}
	},
	Class{
		...site
		name:        'PixivUnlistedExtractor'
		subcategory: 'unlisted'
		pattern:     base_pattern + r'/(?:en/)?artworks/unlisted/(\w+)'
		example:     'https://www.pixiv.net/en/artworks/unlisted/a1b2c3d4e5f6g7h8i9j0'
		new:         fn () Site {
			return &PixivUnlisted{}
		}
	},
	Class{
		...site
		name:          'PixivFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'bookmarks', '{user_bookmark[id]} {user_bookmark[account]}']
		archive_fmt:   'f_{user_bookmark[id]}_{id}{num}.{extension}'
		pattern:       base_pattern + r'/(?:(?:en/)?users/(\d+)/(bookmarks/artworks|following)(?:/([^/?#]+))?|bookmark\.php)(?:\?([^#]*))?'
		example:       'https://www.pixiv.net/en/users/12345/bookmarks/artworks'
		new:           fn () Site {
			return &PixivFavorite{}
		}
	},
	Class{
		...site
		name:          'PixivRankingExtractor'
		subcategory:   'ranking'
		directory_fmt: ['{category}', 'rankings', '{ranking[mode]}', '{ranking[date]}']
		archive_fmt:   'r_{ranking[mode]}_{ranking[date]}_{id}{num}.{extension}'
		pattern:       base_pattern + r'/ranking\.php(?:\?([^#]*))?'
		example:       'https://www.pixiv.net/ranking.php'
		new:           fn () Site {
			return &PixivRanking{}
		}
	},
	Class{
		...site
		name:          'PixivSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'search', '{search[word]}']
		archive_fmt:   's_{search[word]}_{id}{num}.{extension}'
		pattern:       base_pattern + r'/(?:(?:en/)?tags/([^/?#]+)(?:/[^/?#]+)?/?|search(?:\.php)?)(?:\?([^#]+))?'
		example:       'https://www.pixiv.net/en/tags/TAG'
		new:           fn () Site {
			return &PixivSearch{}
		}
	},
	Class{
		...site
		name:          'PixivFollowedExtractor'
		subcategory:   'followed'
		directory_fmt: ['{category}', 'following']
		archive_fmt:   'F_{user_follow[id]}_{id}{num}.{extension}'
		pattern:       base_pattern + r'/bookmark_new_illust\.php'
		example:       'https://www.pixiv.net/bookmark_new_illust.php'
		new:           fn () Site {
			return &PixivFollowed{}
		}
	},
	Class{
		...site
		name:          'PixivPixivisionExtractor'
		subcategory:   'pixivision'
		directory_fmt: ['{category}', 'pixivision', '{pixivision_id} {pixivision_title}']
		archive_fmt:   'V{pixivision_id}_{id}{suffix}.{extension}'
		pattern:       r'(?:https?://)?(?:www\.)?pixivision\.net/(?:en/)?a/(\d+)'
		example:       'https://www.pixivision.net/en/a/12345'
		new:           fn () Site {
			return &PixivPixivision{}
		}
	},
	Class{
		...site
		name:          'PixivSeriesExtractor'
		subcategory:   'series'
		directory_fmt: ['{category}', '{user[id]} {user[account]}', '{series[id]} {series[title]}']
		filename_fmt:  '{num_series:>03}_{id}_p{num}.{extension}'
		pattern:       base_pattern + r'/user/(\d+)/series/(\d+)'
		example:       'https://www.pixiv.net/user/12345/series/12345'
		new:           fn () Site {
			return &PixivSeries{}
		}
	},
	Class{
		...site
		name:          'PixivSketchExtractor'
		subcategory:   'sketch'
		directory_fmt: ['{category}', 'sketch', '{user[unique_name]}']
		filename_fmt:  '{post_id} {id}.{extension}'
		archive_fmt:   'S{user[id]}_{id}'
		root:          'https://sketch.pixiv.net'
		pattern:       r'(?:https?://)?sketch\.pixiv\.net/@([^/?#]+)'
		example:       'https://sketch.pixiv.net/@USER'
		new:           fn () Site {
			return &PixivSketch{}
		}
	},
	Class{
		...site
		name:             'PixivNovelNovelExtractor'
		category:         'pixiv-novel'
		subcategory:      'novel'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'/n(?:ovel/show\.php\?id=|/)(\d+)'
		example:          'https://www.pixiv.net/novel/show.php?id=12345'
		new:              fn () Site {
			return &PixivNovelNovel{}
		}
	},
	Class{
		...site
		name:             'PixivNovelUserExtractor'
		category:         'pixiv-novel'
		subcategory:      'user'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'/(?:en/)?users/(\d+)/novels'
		example:          'https://www.pixiv.net/en/users/12345/novels'
		new:              fn () Site {
			return &PixivNovelUser{}
		}
	},
	Class{
		...site
		name:             'PixivNovelSeriesExtractor'
		category:         'pixiv-novel'
		subcategory:      'series'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'/novel/series/(\d+)'
		example:          'https://www.pixiv.net/novel/series/12345'
		new:              fn () Site {
			return &PixivNovelSeries{}
		}
	},
	Class{
		...site
		name:             'PixivNovelBookmarkExtractor'
		category:         'pixiv-novel'
		subcategory:      'bookmark'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'/(?:en/)?users/(\d+)/bookmarks/novels(?:/([^/?#]+))?(?:/?\?([^#]+))?'
		example:          'https://www.pixiv.net/en/users/12345/bookmarks/novels'
		new:              fn () Site {
			return &PixivNovelBookmark{}
		}
	},
]

const limit_url = 'https://s.pximg.net/common/images/limit_'

// https://s.pximg.net/common/images/limit_sanity_level_360.png
// https://s.pximg.net/common/images/limit_unviewable_360.png
// https://s.pximg.net/common/images/limit_mypixiv_360.png
// https://s.pximg.net/common/images/limit_unknown_360.png

const jump_links = re.re(r'<a href="/jump\.php\?([^"]+)')

// Warnings are those that are only given once.
@[heap]
struct Warnings {
mut:
	phpsessid bool = true
}

const warnings = &Warnings{}

// Pixiv is the base of the pixiv extractors.
struct Pixiv {
	extractor.Extractor
mut:
	api                  &PixivAppAPI = unsafe { nil }
	headers_web          http.Headers // of the session, without those of the app
	load_ugoira          bool
	load_ugoira_original bool
	max_posts            Value
	sanity_workaround    bool
	meta_user            bool
	meta_bookmark        bool
	meta_comments        bool
	meta_captions        bool
	meta_captions_sub    bool // whether upstream has the method that replaces links in captions
	user_id              Value
}

// PixivSite is a site whose items() is work_items().
interface PixivSite {
	Site
mut:
	pixiv() &Pixiv
	extract_files(work Value) ![]Value
	// works emits all relevant 'work' objects.
	works(emit Emit) !
	// metadata collects metadata for the extractor job.
	metadata() !Value
}

fn (mut x Pixiv) pixiv() &Pixiv {
	return unsafe { &x }
}

fn (mut x Pixiv) init() ! {
	x.api = new_api(mut x)!
	ugoira := x.config('ugoira', v(true))
	x.load_ugoira = ugoira.truthy()
	x.load_ugoira_original = ugoira == v('original')
	x.max_posts = x.config('max-posts', v(0))
	x.sanity_workaround = x.config('sanity', v(true)).truthy()
	x.meta_user = x.config('metadata').truthy()
	x.meta_bookmark = x.config('metadata-bookmark').truthy()
	x.meta_comments = x.config('comments').truthy()
	x.meta_captions = x.config('captions').truthy()
	x.meta_captions_sub = x.sanity_workaround || x.meta_captions
}

// work_items is PixivExtractor.items().
fn work_items(mut s PixivSite) ! {
	mut x := s.pixiv()
	tags := x.config('tags', v('japanese'))
	metadata := s.metadata()!

	islice(x.max_posts, fn [mut s] (emit Emit) ! {
		s.works(emit)!
	}, fn [mut s, mut x, tags, metadata] (work Value) ! {
		if !work.at('user', 'id')!.truthy() {
			return
		}

		files := s.extract_files(work)!

		if x.meta_user {
			work.update(x.api.user_detail(v(work.at('user', 'id')!.str()), true)!)
		}
		if x.meta_comments {
			if work.get('total_comments').truthy() && !work.get('_ajax').truthy() {
				work.set('comments', x.illust_comments(work) or { []Value{} })
			} else {
				work.set('comments', []Value{})
			}
		}
		if x.meta_bookmark && work.at('is_bookmarked')!.truthy() {
			detail := x.api.illust_bookmark_detail(work.at('id')!)!
			work.set('tags_bookmark', registered_tags(detail)!)
		}
		if x.meta_captions && !work.get('caption').truthy() && !work.get('_mypixiv').truthy()
			&& !work.get('_ajax').truthy() {
			body := x.request_ajax('/illust/${work.at('id')!}')
			if body.truthy() {
				work.set('caption', x.sanitize_ajax_caption(body.at('illustComment')!)!)
			}
		}

		transform_tags(work, tags)!
		work.set('num', 0)
		work.set('date', dt.parse_iso(work.at('create_date')!))
		work.set('count', files.len)
		work.set('rating', rating(work.at('x_restrict')!))
		work.set('suffix', '')
		work.update(metadata)

		x.yield_directory(work)!
		for num, file in files {
			work.set('num', num)
			url := file.at('url')!.str()
			work.update(file)
			text.nameext_from_url(url, work)
			work.set('date_url', date_from_url(url))
			work.set('hash', hash_of(work.at('filename')!.str()))
			x.yield_url(url, work)!
		}
	})!
}

// islice emits the first `num` values of a generator, or all of them if there is no such limit.
fn islice(num Value, gen fn (Emit) !, emit Emit) ! {
	if !num.truthy() {
		gen(emit)!
		return
	}
	limit := num.int()
	if !(num.is_int() || num.is_bool()) || limit < 0 {
		return value.new_error('ValueError', 'Stop argument for islice() must be None or an integer: 0 <= x <= sys.maxsize.')
	}
	seen := new_list()
	gen(fn [seen, limit, emit] (x Value) ! {
		seen.push(value.none_)
		emit(x)!
		if i64(seen.len()) >= limit {
			return value.stop_iteration()
		}
	}) or { value.stopped(err)! }
}

// transform_tags replaces the tags with their names, in the language of the 'tags' option.
fn transform_tags(work Value, option Value) ! {
	if option == v('original') {
		return
	}
	tags := work.at('tags')!.iter()!
	if option == v('translated') {
		names := new_dict()
		for tag in tags {
			mut name := tag.at('translated_name')!
			if !name.truthy() {
				name = tag.at('name')!
			}
			names.set_key(name, value.none_)!
		}
		work.set('tags', names.key_values())
		return
	}
	mut names := []Value{}
	for tag in tags {
		names << tag.at('name')!
	}
	work.set('tags', names)
}

fn rating(x_restrict Value) Value {
	for num, name in ['General', 'R-18', 'R-18G'] {
		if x_restrict == v(num) {
			return v(name)
		}
	}
	return value.none_
}

fn registered_tags(detail Value) ![]Value {
	mut names := []Value{}
	for tag in detail.at('tags')!.iter()! {
		if tag.at('is_registered')!.truthy() {
			names << tag.at('name')!
		}
	}
	return names
}

// hash_of is what a filename has between its first '-' and its last '_'.
fn hash_of(name string) string {
	start := name.index('-') or { return '' }
	rest := name[start + 1..]
	if !name.contains('_') {
		return value.slice(rest, 0, -1)
	}
	return if rest.contains('_') { rest.all_before_last('_') } else { '' }
}

fn (mut x Pixiv) illust_comments(work Value) ![]Value {
	id := work.at('id')!
	return value.collect(fn [mut x, id] (emit Emit) ! {
		x.api.illust_comments(id, emit)!
	})!
}

fn (mut x Pixiv) extract_files(work Value) ![]Value {
	meta_single_page := work.at('meta_single_page')!
	meta_pages := work.at('meta_pages')!
	work.at('image_urls')!
	work.delete('meta_single_page')
	work.delete('image_urls')
	work.delete('meta_pages')

	if meta_pages.truthy() {
		mut files := []Value{}
		for num, img in meta_pages.iter()! {
			files << dict({
				'url':       img.at('image_urls', 'original')!
				'suffix':    v('_p${num:02}')
				'_fallback': v(fallback_image(img)!)
			})
		}
		return files
	}

	url := meta_single_page.at('original_image_url')!.as_str('startswith')!
	if url.starts_with(limit_url) {
		work_id := work.at('id')!
		x.log.debug('${work_id}: ${url}')

		limit_type := url.all_after_last('/')
		if limit_type in [
			'limit_', // for 'extend_sanity()' inserts
			'limit_unviewable_360.png',
			'limit_sanity_level_360.png',
		] {
			work.set('_ajax', true)
			x.log.warning("${work_id}: 'limit_sanity_level' warning")
			if x.sanity_workaround {
				body := x.request_ajax('/illust/${work_id}')
				if work.at('type')! != v('ugoira') {
					return x.extract_ajax(work, body)!
				}
				if !x.load_ugoira {
					return []
				}
				x.log.info('${work_id}: Retrieving Ugoira AJAX metadata')
				return x.extract_ajax_ugoira(work, body, url) or {
					x.log.traceback(err)
					x.log.warning('${work_id}: Unable to extract Ugoira URL. Provide logged-in cookies to access it')
					return []
				}
			}
		} else if limit_type == 'limit_mypixiv_360.png' {
			work.set('_mypixiv', true)
			x.log.warning("${work_id}: 'My pixiv' locked")
		} else if limit_type == 'limit_unknown_360.png' {
			work.set('_mypixiv', true) // stop further processing
			x.log.warning('${work_id}: Deleted')
		} else {
			work.set('_mypixiv', true) // stop further processing
			x.log.error("${work_id}: Unknown 'limit' URL type: ${limit_type}")
		}
	} else if work.at('type')! != v('ugoira') {
		return [
			dict({
				'url':       v(url)
				'_fallback': work.get('_fallback').or_(v(fallback_image(v(url))!))
			}),
		]
	} else if x.load_ugoira {
		return x.extract_ugoira(work, url) or {
			x.log.warning('${work.at('id')!}: Unable to retrieve Ugoira metatdata (${exception.name(err)} - ${err.msg()})')
			return []
		}
	}

	return []
}

fn (mut x Pixiv) extract_ajax_ugoira(work Value, body Value, url string) ![]Value {
	x.extract_ajax(work, body)!
	return x.extract_ugoira(work, url)!
}

fn (mut x Pixiv) extract_ugoira(work Value, url string) ![]Value {
	id := work.at('id')!
	ajax := work.get('_ajax').truthy()
	mut img_url := v(url)
	mut ugoira := value.none_
	if ajax {
		ugoira = x.request_ajax('/illust/${id}/ugoira_meta')
		img_url = ugoira.at('src')!
	} else {
		ugoira = x.api.ugoira_metadata(id)!
	}
	frames := ugoira.at('frames')!
	work.set('_ugoira_frame_data', frames)
	work.set('frames', frames)
	work.set('_ugoira_original', x.load_ugoira_original)
	work.set('_http_adjust_extension', false)

	if x.load_ugoira_original {
		original := img_url.as_str('rpartition')!
		work.set('date_url', date_from_url(original))

		mut base, sep, mut ext := text.rpartition(original, '_ugoira0.')
		if sep != '' {
			base += '_ugoira'
		} else {
			start, ugoira_, _ := text.rpartition(original, '_ugoira')
			base = start.replace_once('/img-zip-ugoira/', '/img-original/') + ugoira_

			ext = x.existing_extension(base + '0.')!
			if ext == '' {
				ext = 'gif' // the last one that was tried
				x.log.warning('Unable to find Ugoira frame URLs (${id})')
			}
		}

		mut files := []Value{}
		for num in 0 .. frames.len() {
			files << dict({
				'url':                 v('${base}${num}.${ext}')
				'suffix':              v('_p${num:02}')
				'_ugoira_frame_index': v(num)
			})
		}
		return files
	}

	zip_url := if ajax { ugoira.at('originalSrc')! } else { ugoira.at('zip_urls', 'medium')! }
	work.set('date_url', date_from_url(zip_url.str()))
	return [
		dict({
			'url': v(zip_url.as_str('replace')!.replace_once('_ugoira600x600', '_ugoira1920x1080'))
		}),
	]
}

// existing_extension finds the filename extension with which a URL exists, or ''.
fn (mut x Pixiv) existing_extension(base string) !string {
	for ext in ['jpg', 'png', 'gif'] {
		x.request(base + ext, method: 'HEAD') or {
			if exception.is_a(err, .http) {
				continue
			}
			return err
		}
		return ext
	}
	return ''
}

// request_ajax is the 'body' of a response of the website's API, or None after an error.
fn (mut x Pixiv) request_ajax(endpoint string) Value {
	url := '${x.root}/ajax${endpoint}'
	data := x.request_json(url, headers: x.headers_web, fatal: .no) or { return value.none_ }
	if !data.get('error').truthy() {
		return data.at('body') or { value.none_ }
	}

	x.log.debug('Server response: ${util.json_dumps(data)}')
	msg := data.get('message')
	if msg == v('An unknown error occurred') {
		x.log.error("Invalid 'PHPSESSID' cookie")
	} else {
		x.log.error("'${msg.or_(v('General Error'))}'")
	}
	return value.none_
}

// ajax_keys has the names of the app's API, and what the website's API calls them.
const ajax_keys = {
	'title':             'illustTitle'
	'image_urls':        'urls'
	'create_date':       'createDate'
	'width':             'width'
	'height':            'height'
	'sanity_level':      'sl'
	'total_view':        'viewCount'
	'total_comments':    'commentCount'
	'total_bookmarks':   'bookmarkCount'
	'restrict':          'restrict'
	'x_restrict':        'xRestrict'
	'illust_ai_type':    'aiType'
	'illust_book_style': 'bookStyle'
}

fn (mut x Pixiv) extract_ajax(work Value, body Value) ![]Value {
	work.set('_ajax', true)
	url := x.extract_ajax_url(body)!
	if url == '' {
		return []
	}

	for key_app, key_ajax in ajax_keys {
		work.set(key_app, body.at(key_ajax)!)
	}

	work.set('user', dict({
		'account':            body.at('userAccount')!
		'id':                 body.at('userId')!.to_int()!
		'is_followed':        v(false)
		'name':               body.at('userName')!
		'profile_image_urls': new_dict()
	}))

	if !work.has('is_bookmarked') {
		work.set('is_bookmarked', body.get('bookmarkData').truthy())
	}

	tags := new_list()
	work.set('tags', tags)
	for tag in body.at('tags', 'tags')!.iter()! {
		tags.push(dict({
			'name':            tag.at('tag')!
			'translated_name': tag.at('translation', 'en') or { value.none_ }
		}))
	}

	work.set('caption', x.sanitize_ajax_caption(body.at('illustComment')!)!)
	count := body.at('pageCount')!
	work.set('page_count', count)
	if count == v(1) {
		return [dict({
			'url': v(url)
		})]
	}

	base, _, ext := text.rpartition(url, '_p0.')
	mut files := []Value{}
	for num in 0 .. int(count.int()) {
		files << dict({
			'url':    v('${base}_p${num}.${ext}')
			'suffix': v('_p${num:02}')
		})
	}
	return files
}

// extract_ajax_url is the URL of the original image of a work, or ''.
fn (mut x Pixiv) extract_ajax_url(body Value) !string {
	original := body.at('urls', 'original') or { value.none_ }
	if original.truthy() {
		return original.str()
	}

	thumbnail := user_illust_url(body) or { return '' }
	square1200 := thumbnail.as_str('rpartition')!
	base, _, _ := text.rpartition(square1200, '_p0')
	mut parts := base.split('/')
	if parts.len < 6 {
		x.log.warning('${body.at('id')!}: ${square1200.all_after_last('/')}')
		return ''
	}

	parts.delete_many(3, 2)
	parts[3] = 'img-original'
	url := parts.join('/') + '_p0.'
	ext := x.existing_extension(url)!
	return if ext == '' { '' } else { url + ext }
}

fn user_illust_url(body Value) !Value {
	return body.at('userIllusts', body.at('id')!.to_str()!, 'url')!
}

fn (x &Pixiv) sanitize_ajax_caption(caption Value) !string {
	if !caption.truthy() {
		return ''
	}
	if !x.meta_captions_sub {
		return value.new_error('AttributeError', "'${x.name}' object has no attribute 'meta_captions_sub'")
	}
	return text.unescape(jump_links.sub_fn(fn (m re.Match) string {
		return '<a href="' + text.unquote(m.group(1))
	}, caption.str()))
}

// fallback_image has the URLs of the smaller versions of an image: of its URL, or of an entry of
// 'meta_pages'.
fn fallback_image(src Value) ![]Value {
	urls := if src.is_str() { value.none_ } else { src.at('image_urls')! }
	orig := if src.is_str() { src.s } else { urls.at('original')!.str() }

	base, _, _ := text.rpartition(orig, '.')
	mut fallback := [v(base.replace_once('-original/', '-master/') + '_master1200.jpg')]
	for fmt in ['large', 'medium', 'square_medium'] {
		if urls.has(fmt) {
			fallback << urls.at(fmt)!
		}
	}
	return fallback
}

// date_from_url is the date in the path of a file's URL, or None. It is one of Japan's time zone.
fn date_from_url(url string) Value {
	parts := url.split('/')
	if parts.len != 12 {
		return value.none_
	}
	mut n := []int{}
	for part in parts[5..11] {
		n << int((v(part).to_int() or { return value.none_ }).int())
	}
	date := dt.datetime(n[0], n[1], n[2], n[3], n[4], n[5]) or { return value.none_ }
	return v(date.add(dt.timedelta(hours: -9)) or { return value.none_ })
}

fn make_work(kind Value, url string, user Value) !Value {
	p := url.split('/')
	if p.len == 10 {
		return value.new_error('IndexError', 'list index out of range')
	}
	return dict({
		'create_date':      if p.len > 9 {
			v('${p[5]}-${p[6]}-${p[7]}T${p[8]}:${p[9]}:${p[10]}+09:00')
		} else {
			value.none_
		}
		'height':           v(0)
		'id':               kind
		'image_urls':       value.none_
		'meta_pages':       new_list()
		'meta_single_page': dict({
			'original_image_url': v(url)
		})
		'page_count':       v(1)
		'sanity_level':     v(0)
		'total_comments':   v(0)
		'is_bookmarked':    v(false)
		'tags':             new_list()
		'title':            kind
		'type':             kind
		'user':             user
		'width':            v(0)
		'x_restrict':       v(0)
	})
}

fn (mut x Pixiv) works(emit Emit) ! {}

fn (mut x Pixiv) metadata() !Value {
	return new_dict()
}

// log_cursor is finalize() of the bookmarks of illustrations and novels.
fn (mut x Pixiv) log_cursor(status int) ! {
	if status == 0 {
		return
	}
	if isnil(x.api) {
		return value.new_error('AttributeError', "'${x.name}' object has no attribute 'api'")
	}
	bid := x.api.params.get('max_bookmark_id')
	if bid.truthy() {
		x.log.info("Use '-o cursor=${bid}' to continue downloading from the current position")
	}
}

// PixivUser is for a pixiv user profile.
struct PixivUser {
	Pixiv
}

fn (mut x PixivUser) items() ! {
	mut sketch := ''
	inc := x.config('include')
	if inc.truthy() && (inc.contains('sketch') || inc == v('all')) {
		x.dispatch = false // so that it gets a session
		extractor.prepare(mut x)!
		mut pixiv := x.pixiv()
		mut api := new_api(mut pixiv)!
		user := api.user_detail(v(x.group(0)), true)!
		sketch = 'https://sketch.pixiv.net/@' + user.at('user', 'account')!.to_str()!
	}

	base := '${x.root}/users/${x.group(0)}/'
	x.dispatch_extractors([
		['PixivAvatarExtractor', base + 'avatar'],
		['PixivBackgroundExtractor', base + 'background'],
		['PixivArtworksExtractor', base + 'artworks'],
		['PixivFavoriteExtractor', base + 'bookmarks/artworks'],
		['PixivNovelBookmarkExtractor', base + 'bookmarks/novels'],
		['PixivNovelUserExtractor', base + 'novels'],
		['PixivSketchExtractor', sketch],
	],
		default: ['artworks']
		alt:     [['bookmark', 'novel-bookmark', ''], ['user', 'novel-user', '']]
	)!
}

// PixivArtworks is for artworks of a pixiv user.
struct PixivArtworks {
	Pixiv
mut:
	tag   string
	index int // of the last ID that extend_sanity() has not emitted yet
}

fn (mut x PixivArtworks) init() ! {
	x.Pixiv.init()!

	if x.group(1) != '' {
		x.tag = text.unquote(x.group(1))
	} else if x.group(3) != '' {
		// V bug: https://github.com/vlang/v/issues/35902
		query := text.parse_query(x.group(3))
		x.tag = query.get_or('tag', '').str()
	}
	x.user_id = v(if x.group(0) != '' { x.group(0) } else { x.group(2) })

	mut w := unsafe { warnings }
	if x.sanity_workaround && w.phpsessid {
		w.phpsessid = false
		if x.cookies.get('PHPSESSID', x.cookies_domain) == none {
			x.log.warning("No 'PHPSESSID' cookie set. Can detect only non R-18 'limit_sanity_level' works.")
		}
	}
}

fn (mut x PixivArtworks) items() ! {
	work_items(mut x)!
}

fn (mut x PixivArtworks) metadata() !Value {
	if x.config('metadata').truthy() {
		x.api.user_detail(x.user_id, true)!
	}
	return new_dict()
}

fn (mut x PixivArtworks) works(emit Emit) ! {
	mut ajax_ids := []i64{}
	if x.sanity_workaround {
		body := x.request_ajax('/user/${x.user_id}/profile/all')
		if body.truthy() {
			ajax_ids = artwork_ids(body) or {
				x.log.traceback(err)
				x.log.warning('u${x.user_id}: Failed to collect artwork IDs using AJAX API')
				[]i64{}
			}
		}
	}

	tag := text.lower(x.tag)
	x.extend_sanity(ajax_ids, fn [tag, emit] (work Value) ! {
		if tag != '' {
			mut names := []string{}
			for t in work.at('tags')!.iter()! {
				names << text.lower(t.at('name')!.as_str('lower')!)
			}
			if tag !in names {
				return
			}
		}
		emit(work)!
	})!
}

// artwork_ids are the sorted IDs of all works in a user's profile.
fn artwork_ids(body Value) ![]i64 {
	mut ids := []i64{}
	for key in ['illusts', 'manga'] {
		for id in body.at(key)!.iter()! {
			ids << id.to_int()!.int()
		}
	}
	ids.sort()
	return ids
}

// extend_sanity emits the user's works, and in between those that only the website's API has.
fn (mut x PixivArtworks) extend_sanity(ajax_ids []i64, emit Emit) ! {
	user := dict({
		'id': v(1)
	})
	x.index = ajax_ids.len - 1

	x.api.user_illusts(x.user_id, fn [mut x, ajax_ids, user, emit] (work Value) ! {
		for x.index >= 0 {
			ajax_id := ajax_ids[x.index]
			order := v(ajax_id).compare(work.at('id')!)!
			if order < 0 {
				break
			}
			x.index--
			if order == 0 {
				break
			}
			x.log.debug('Inserting work ${ajax_id}')
			emit(make_work(v(ajax_id), limit_url, user)!)!
		}

		emit(work)!
	})!

	for x.index >= 0 {
		ajax_id := ajax_ids[x.index]
		x.log.debug('Inserting work ${ajax_id}')
		emit(make_work(v(ajax_id), limit_url, user)!)!
		x.index--
	}
}

// init_image is _init() of the avatar and the background.
fn (mut x Pixiv) init_image() ! {
	x.init()!
	x.sanity_workaround = false
	x.meta_bookmark = false
	x.meta_comments = false
	x.meta_captions = false
}

// PixivAvatar is for pixiv avatars.
struct PixivAvatar {
	Pixiv
}

fn (mut x PixivAvatar) init() ! {
	x.Pixiv.init_image()!
}

fn (mut x PixivAvatar) items() ! {
	work_items(mut x)!
}

fn (mut x PixivAvatar) works(emit Emit) ! {
	user := x.api.user_detail(v(x.group(0)), true)!.at('user')!
	url := user.at('profile_image_urls', 'medium')!.as_str('replace')!.replace('_170.', '.')
	emit(make_work(v('avatar'), url, user)!)!
}

// PixivBackground is for pixiv background banners.
struct PixivBackground {
	Pixiv
}

fn (mut x PixivBackground) init() ! {
	x.Pixiv.init_image()!
}

fn (mut x PixivBackground) items() ! {
	work_items(mut x)!
}

fn (mut x PixivBackground) works(emit Emit) ! {
	detail := x.api.user_detail(v(x.group(0)), true)!
	background := detail.at('profile', 'background_image_url')!
	if !background.truthy() {
		return
	}
	mut url := background.str()
	if url.contains('/c/') {
		mut parts := url.split('/')
		parts.delete_many(3, 2)
		url = parts.join('/')
	}
	url = url.replace('_master1200.', '.')
	work := make_work(v('background'), url, detail.at('user')!)!
	if url.ends_with('.jpg') {
		url = url[..url.len - 4]
		work.set('_fallback', [url + '.png', url + '.gif'])
	}
	emit(work)!
}

// PixivMe is for pixiv.me URLs.
struct PixivMe {
	Pixiv
}

fn (mut x PixivMe) items() ! {
	url := 'https://pixiv.me/' + x.group(0)
	location := x.request_location(url, notfound: 'user')!
	x.yield_queue(location, dict({
		'_extractor': v('PixivUserExtractor')
	}))!
}

// PixivWork is for a single pixiv work/illustration.
struct PixivWork {
	Pixiv
mut:
	illust_id Value
}

fn (mut x PixivWork) setup() ! {
	x.illust_id = v(if x.group(0) != '' { x.group(0) } else { x.group(1) })
}

fn (mut x PixivWork) items() ! {
	work_items(mut x)!
}

fn (mut x PixivWork) works(emit Emit) ! {
	emit(x.api.illust_detail(x.illust_id)!)!
	if x.config('related', v(false)).truthy() {
		x.api.illust_related(x.illust_id, emit)!
	}
}

// PixivUnlisted is for unlisted pixiv illustrations.
struct PixivUnlisted {
	Pixiv
}

fn (mut x PixivUnlisted) items() ! {
	work_items(mut x)!
}

fn (mut x PixivUnlisted) extract_files(work Value) ![]Value {
	id := work.at('id')!
	body := x.request_ajax('/illust/unlisted/${id}')
	work.set('id_unlisted', id)
	work.set('id', text.parse_int(body.at('illustId')!))
	return x.extract_ajax(work, body)!
}

fn (mut x PixivUnlisted) works(emit Emit) ! {
	emit(dict({
		'id':   v(x.group(0))
		'user': dict({
			'id': v(1)
		})
	}))!
}

// PixivFavorite is for all favorites/bookmarks of a pixiv user.
struct PixivFavorite {
	Pixiv
mut:
	query     Value
	following bool // whether it is for the users that a user follows
}

fn (mut x PixivFavorite) setup() ! {
	x.query = text.parse_query(x.group(3))
	mut subcategory := x.cls.subcategory

	x.user_id = v(x.group(0))
	if x.group(0) == '' {
		x.user_id = x.query.get('id')
		if !x.user_id.truthy() {
			subcategory = 'bookmark'
		}
	}

	if x.group(1) == 'following' || x.query.get('type') == v('user') {
		subcategory = 'following'
		x.following = true
	}

	x.set_category(x.cls.category, subcategory)
}

fn (mut x PixivFavorite) items() ! {
	if x.following {
		x.items_following()!
	} else {
		work_items(mut x)!
	}
}

fn (mut x PixivFavorite) works(emit Emit) ! {
	mut tag := value.none_
	if x.query.has('tag') {
		tag = v(text.unquote(x.query.at('tag')!.str()))
	} else if x.group(2) != '' {
		tag = v(text.unquote(x.group(2)))
	}

	x.api.user_bookmarks_illust(x.user_id, tag, restrict_of(x.query), x.config('cursor'), emit)!
}

// restrict_of tells which bookmarks a URL is for.
fn restrict_of(query Value) string {
	return if query.get('rest') == v('hide') { 'private' } else { 'public' }
}

fn (mut x PixivFavorite) metadata() !Value {
	mut user := value.none_
	if x.user_id.truthy() {
		user = x.api.user_detail(x.user_id, true)!.at('user')!
	} else {
		x.api.login()!
		user = x.api.user
	}

	x.user_id = user.at('id')!
	return dict({
		'user_bookmark': user
	})
}

fn (mut x PixivFavorite) finalize(status int) ! {
	x.log_cursor(status)!
}

fn (mut x PixivFavorite) items_following() ! {
	x.api.user_following(x.user_id, restrict_of(x.query), fn [mut x] (preview Value) ! {
		user := preview.at('user')!
		user.set('_extractor', 'PixivUserExtractor')
		url := 'https://www.pixiv.net/users/${user.at('id')!}'
		x.yield_queue(url, user)!
	})!
}

// PixivRanking is for pixiv ranking pages.
struct PixivRanking {
	Pixiv
mut:
	mode    string
	date    string
	type_   Value
	ranking Value
}

fn (mut x PixivRanking) items() ! {
	work_items(mut x)!
}

fn (mut x PixivRanking) works(emit Emit) ! {
	x.api.illust_ranking(x.mode, x.date, fn [mut x, emit] (work Value) ! {
		if x.type_.truthy() && work.at('type')! != x.type_ {
			return
		}
		x.ranking.set('rank', x.ranking.get('rank').int() + 1)
		emit(work)!
	})!
}

const ranking_modes = {
	'daily':        'day'
	'daily_r18':    'day_r18'
	'daily_ai':     'day_ai'
	'daily_r18_ai': 'day_r18_ai'
	'weekly':       'week'
	'weekly_r18':   'week_r18'
	'monthly':      'month'
	'male':         'day_male'
	'male_r18':     'day_male_r18'
	'female':       'day_female'
	'female_r18':   'day_female_r18'
	'original':     'week_original'
	'rookie':       'week_rookie'
	'r18g':         'week_r18g'
}

fn (mut x PixivRanking) metadata() !Value {
	query := text.parse_query(x.group(0))

	mode := text.lower(query.get_or('mode', 'daily').str())
	x.mode = ranking_modes[mode] or { return exception.abort("Invalid mode '${mode}'") }

	date := query.get('date').or_(v('')).str()
	if date != '' {
		digits := date.runes()
		if digits.len == 8 && digits.all(unicodedata.is_decimal(it)) {
			x.date = '${value.slice(date, 0, 4)}-${value.slice(date, 4, 6)}-${value.slice(date, 6, 8)}'
		} else {
			x.log.warning("invalid date '${date}'")
		}
	}
	if x.date == '' {
		x.date = dt.now().add(dt.timedelta(days: -1))!.strftime('%Y-%m-%d')
	}

	x.type_ = query.get('content')

	x.ranking = dict({
		'mode': v(x.mode)
		'date': v(x.date)
		'rank': v(0)
		'type': x.type_.or_(v('all'))
	})
	return dict({
		'ranking': x.ranking
	})
}

// PixivSearch is for pixiv search results.
struct PixivSearch {
	Pixiv
mut:
	word       string
	sort       string
	target     string
	date_start Value
	date_end   Value
}

fn (mut x PixivSearch) items() ! {
	work_items(mut x)!
}

fn (mut x PixivSearch) works(emit Emit) ! {
	x.api.search_illust(x.word, emit,
		sort:       v(x.sort)
		target:     v(x.target)
		date_start: x.date_start
		date_end:   x.date_end
	)!
}

const search_orders = {
	'date':             'date_asc'
	'date_d':           'date_desc'
	'popular_d':        'popular_desc'
	'popular_male_d':   'popular_male_desc'
	'popular_female_d': 'popular_female_desc'
}

const search_modes = {
	'tag':        'partial_match_for_tags'
	's_tag':      'partial_match_for_tags'
	'tag_full':   'exact_match_for_tags'
	's_tag_full': 'exact_match_for_tags'
	'tc':         'title_and_caption'
	's_tc':       'title_and_caption'
}

fn (mut x PixivSearch) metadata() !Value {
	query := text.parse_query(x.group(1))

	if x.group(0) != '' {
		x.word = text.unquote(x.group(0))
	} else {
		word := query.get('q').or_(query.get('word'))
		if word.is_none() {
			return exception.abort('Missing search term')
		}
		x.word = word.str()
	}

	sort := query.get_or('order', 'date_d').str()
	x.sort = search_orders[sort] or { return exception.abort("Invalid search order '${sort}'") }

	target := query.get_or('s_mode', 's_tag_full').str()
	x.target = search_modes[target] or {
		return exception.abort("Invalid search mode '${target}'")
	}

	x.date_start = query.get('scd')
	x.date_end = query.get('ecd')

	return dict({
		'search': dict({
			'word':       v(x.word)
			'sort':       v(x.sort)
			'target':     v(x.target)
			'date_start': x.date_start
			'date_end':   x.date_end
		})
	})
}

// PixivFollowed is for new illustrations from your followed artists.
struct PixivFollowed {
	Pixiv
}

fn (mut x PixivFollowed) items() ! {
	work_items(mut x)!
}

fn (mut x PixivFollowed) works(emit Emit) ! {
	x.api.illust_follow('all', emit)!
}

fn (mut x PixivFollowed) metadata() !Value {
	x.api.login()!
	return dict({
		'user_follow': x.api.user
	})
}

// PixivPixivision is for illustrations from a pixivision article.
struct PixivPixivision {
	Pixiv
mut:
	page string
}

fn (mut x PixivPixivision) items() ! {
	work_items(mut x)!
}

fn (mut x PixivPixivision) works(emit Emit) ! {
	for illust_id in util.unique_sequence(text.extract_iter(x.page,
		'<a href="https://www.pixiv.net/en/artworks/', '"')) {
		emit(x.api.illust_detail(v(illust_id.all_before('?')))!)!
	}
}

fn (mut x PixivPixivision) metadata() !Value {
	url := 'https://www.pixivision.net/en/a/' + x.group(0)
	x.page = x.request(url,
		headers: {
			'User-Agent': 'Mozilla/5.0'
		}
	)!.text()

	title := text.extr(x.page, '<title>', '<')
	return dict({
		'pixivision_id':    v(x.group(0))
		'pixivision_title': v(text.unescape(title))
	})
}

// PixivSeries is for illustrations from a Pixiv series.
struct PixivSeries {
	Pixiv
mut:
	series     Value
	num_series Value
}

fn (mut x PixivSeries) items() ! {
	work_items(mut x)!
}

fn (mut x PixivSeries) works(emit Emit) ! {
	x.api.illust_series(v(x.group(1)), 0, fn [mut x, emit] (work Value) ! {
		if x.series.is_none() {
			x.series = x.api.data
			if !x.series.is_dict() {
				return value.new_error('AttributeError', "'${x.series.type_name()}' object has no attribute 'pop'")
			}
			x.num_series = x.series.at('series_work_count')!
			x.series.delete('series_work_count')
			x.series.set('total', x.num_series)
		} else {
			x.num_series = v(x.num_series.int() - 1)
		}

		work.set('num_series', x.num_series)
		work.set('series', x.series)
		emit(work)!
	})!
}

// PixivSketch is for user pages on sketch.pixiv.net.
struct PixivSketch {
	extractor.Extractor
}

fn (mut x PixivSketch) items() ! {
	headers := dict({
		'Referer': v('${x.root}/@${x.group(0)}')
	})

	x.posts(fn [mut x, headers] (post Value) ! {
		media := post.at('media')!
		post.set('post_id', post.at('id')!)
		post.set('date', dt.parse_iso(post.at('created_at')!))
		util.delete_items(post, ['id', 'media', '_links'])

		x.yield_directory(post)!
		post.set('_http_headers', headers)

		for photo in media.iter()! {
			original := photo.at('photo', 'original')!
			post.set('id', photo.at('id')!)
			post.set('width', original.at('width')!)
			post.set('height', original.at('height')!)

			url := original.at('url')!.str()
			text.nameext_from_url(url, post)
			x.yield_url(url, post)!
		}
	})!
}

fn (mut x PixivSketch) posts(emit Emit) ! {
	username := x.group(0)
	mut url := '${x.root}/api/walls/@${username}/posts/public.json'
	headers := {
		'Accept':           'application/vnd.sketch-v4+json'
		'Referer':          x.root + '/'
		'X-Requested-With': '${x.root}/@${username}'
	}

	for {
		data := x.request_json(url, headers: headers)!
		for post in data.at('data', 'items')!.iter()! {
			emit(post)!
		}

		next_url := data.at('_links')!.get('next')
		if !next_url.truthy() {
			return
		}
		url = x.root + next_url.at('href')!.to_str()!
	}
}

// --------------------------------------------------------------------
// Novels

// NovelSite is a site whose items() is novel_items().
interface NovelSite {
	Site
mut:
	pixiv() &Pixiv
	// novels emits the novels.
	novels(emit Emit) !
}

// novel_items is PixivNovelExtractor.items().
fn novel_items(mut s NovelSite) ! {
	mut x := s.pixiv()
	tags := x.config('tags', v('japanese'))
	embeds := x.config('embeds').truthy()
	covers := x.config('covers').truthy()

	islice(x.max_posts, fn [mut s] (emit Emit) ! {
		s.novels(emit)!
	}, fn [mut x, tags, embeds, covers] (novel Value) ! {
		if x.meta_user {
			novel.update(x.api.user_detail(v(novel.at('user', 'id')!.str()), true)!)
		}
		if x.meta_comments {
			if novel.get('total_comments').truthy() {
				novel.set('comments', x.novel_comments(novel)!)
			} else {
				novel.set('comments', []Value{})
			}
		}
		if x.meta_bookmark && novel.at('is_bookmarked')!.truthy() {
			detail := x.api.novel_bookmark_detail(novel.at('id')!)!
			novel.set('tags_bookmark', registered_tags(detail)!)
		}
		transform_tags(novel, tags)!
		novel.set('num', 0)
		novel.set('date', dt.parse_iso(novel.at('create_date')!))
		novel.set('rating', rating(novel.at('x_restrict')!))
		novel.set('suffix', '')

		x.yield_directory(novel)!

		text_ := x.novel_text(novel) or {
			x.log.warning('Unable to download novel ${novel.at('id')!}')
			return
		}
		content := text_.to_str()!

		novel.set('extension', 'txt')
		x.yield_url('text:' + content, novel)!

		if covers {
			_, _, path := text.partition(novel.at('image_urls', 'large')!.as_str('partition')!,
				'/img/')
			name, _, _ := text.rpartition(path, '.')
			url := 'https://i.pximg.net/novel-cover-original/img/' + name.replace('_master1200', '')
			novel.set('date_url', date_from_url(url))
			count_file(novel)!
			novel.set('_fallback', [url + '.png'])
			url_jpg := url + '.jpg'
			text.nameext_from_url(url_jpg, novel)
			x.yield_url(url_jpg, novel)!
			novel.delete('_fallback')
		}

		if embeds {
			x.novel_embeds(novel, content)!
		}
	})!
}

fn (mut x Pixiv) novel_comments(novel Value) ![]Value {
	id := novel.at('id')!
	return value.collect(fn [mut x, id] (emit Emit) ! {
		x.api.novel_comments(id, emit)!
	})!
}

fn (mut x Pixiv) novel_text(novel Value) !Value {
	return x.api.novel_webview(novel.at('id')!)!.at('text')!
}

// count_file sets the number of the next file of a novel.
fn count_file(novel Value) ! {
	num := novel.at('num')!.int() + 1
	novel.set('num', num)
	novel.set('suffix', '_p${num:02}')
}

// novel_embeds yields the images that are part of a novel's text.
fn (mut x Pixiv) novel_embeds(novel Value, content string) ! {
	mut desktop := false
	mut illusts := []string{}

	for marker in text.extract_iter(content, '[', ']') {
		if marker.starts_with('uploadedimage:') {
			desktop = true
		} else if marker.starts_with('pixivimage:') {
			id := marker[11..].all_before('-')
			if id !in illusts {
				illusts << id
			}
		}
	}

	if desktop {
		images := x.novel_images(novel) or {
			x.log.warning('${novel.at('id')!}: Failed to get embedded novel images (${exception.name(err)}: ${err.msg()})')
			[]Value{}
		}

		for image in images {
			urls := image.at('urls')!
			image.delete('urls')
			url := urls.at('original')!.str()
			novel.update(image)
			novel.set('date_url', date_from_url(url))
			count_file(novel)!
			text.nameext_from_url(url, novel)
			x.yield_url(url, novel)!
		}
	}

	if illusts.len > 0 {
		novel.set('_extractor', 'PixivWorkExtractor')
		novel.set('date_url', value.none_)
		for illust_id in illusts {
			count_file(novel)!
			x.yield_queue('${x.root}/artworks/${illust_id}', novel)!
		}
	}
}

fn (mut x Pixiv) novel_images(novel Value) ![]Value {
	images := x.request_ajax('/novel/${novel.at('id')!}').at('textEmbeddedImages')!
	if !images.is_dict() {
		return value.new_error('AttributeError', "'${images.type_name()}' object has no attribute 'values'")
	}
	return images.values()
}

// PixivNovelNovel is for pixiv novels.
struct PixivNovelNovel {
	Pixiv
}

fn (mut x PixivNovelNovel) items() ! {
	novel_items(mut x)!
}

fn (mut x PixivNovelNovel) novels(emit Emit) ! {
	novel := x.api.novel_detail(v(x.group(0)))!
	if x.config('full-series').truthy() && novel.at('series')!.truthy() {
		x.subcategory = 'series'
		x.api.novel_series(novel.at('series', 'id')!, emit)!
		return
	}
	emit(novel)!
}

// PixivNovelUser is for pixiv users' novels.
struct PixivNovelUser {
	Pixiv
}

fn (mut x PixivNovelUser) items() ! {
	novel_items(mut x)!
}

fn (mut x PixivNovelUser) novels(emit Emit) ! {
	x.api.user_novels(v(x.group(0)), emit)!
}

// PixivNovelSeries is for pixiv novel series.
struct PixivNovelSeries {
	Pixiv
}

fn (mut x PixivNovelSeries) items() ! {
	novel_items(mut x)!
}

fn (mut x PixivNovelSeries) novels(emit Emit) ! {
	x.api.novel_series(v(x.group(0)), emit)!
}

// PixivNovelBookmark is for bookmarked pixiv novels.
struct PixivNovelBookmark {
	Pixiv
}

fn (mut x PixivNovelBookmark) items() ! {
	novel_items(mut x)!
}

fn (mut x PixivNovelBookmark) novels(emit Emit) ! {
	tag := if x.group(1) != '' { v(text.unquote(x.group(1))) } else { value.none_ }
	restrict := restrict_of(text.parse_query(x.group(2)))
	x.api.user_bookmarks_novel(v(x.group(0)), tag, restrict, x.config('cursor'), emit)!
}

fn (mut x PixivNovelBookmark) finalize(status int) ! {
	x.log_cursor(status)!
}
