// Copyright 2014-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://danbooru.donmai.us/ and other Danbooru instances
module danbooru

import gallery_dl.dt
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.http
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, collect, dict, new_list, v }

const family = extractor.new_family('Danbooru', [
	Instance{
		category: 'danbooru'
		pattern:  r'(?:(?:danbooru|hijiribe|sonohara|safebooru)\.donmai\.us|donmai\.moe)'
		info:     dict({
			'cookies-domain': value.none_
		})
	},
	Instance{
		category: 'atfbooru'
		root:     'https://booru.allthefallen.moe'
		pattern:  r'booru\.allthefallen\.moe'
		info:     dict({
			'cookies-domain': v('booru.allthefallen.moe')
		})
	},
	Instance{
		category: 'aibooru'
		pattern:  r'(?:safe\.|general\.)?aibooru\.(?:online|download)'
		info:     dict({
			'cookies-domain': v('.aibooru.online')
		})
	},
	Instance{
		category: 'booruvar'
		root:     'https://booru.borvar.art'
		pattern:  r'booru\.borvar\.art'
		info:     dict({
			'cookies-domain':  v('.borvar.art')
			'cookies-session': v('_booruvar_session')
		})
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:     'Danbooru'
	filename_fmt:     '{category}_{id}_{filename}.{extension}'
	useragent:        util.useragent_gallerydl
	request_interval: '0.5-1.5'
	family:           family
}

pub const classes = [
	Class{
		...site
		name:          'DanbooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'/posts\?(?:[^&#]*&)*tags=([^&#]*)'
		example:       'https://danbooru.donmai.us/posts?tags=TAG'
		new:           fn () Site {
			return &DanbooruTag{}
		}
	},
	Class{
		...site
		name:          'DanbooruRandomExtractor'
		subcategory:   'random'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'/posts/random(?:\?(?:[^&#]*&)*tags=([^&#]*))?'
		example:       'https://danbooru.donmai.us/posts/random?tags=TAG'
		new:           fn () Site {
			return &DanbooruRandom{}
		}
	},
	Class{
		...site
		name:          'DanbooruPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool[id]} {pool[name]}']
		filename_fmt:  '{num:>04}_{id}_{filename}.{extension}'
		archive_fmt:   'p_{pool[id]}_{id}'
		pattern:       r'/pool(?:s|/show)/(\d+)'
		example:       'https://danbooru.donmai.us/pools/12345'
		new:           fn () Site {
			return &DanbooruPool{}
		}
	},
	Class{
		...site
		name:          'DanbooruFavgroupExtractor'
		subcategory:   'favgroup'
		directory_fmt: ['{category}', 'Favorite Groups', '{favgroup[id]} {favgroup[name]}']
		filename_fmt:  '{num:>04}_{id}_{filename}.{extension}'
		archive_fmt:   'fg_{favgroup[id]}_{id}'
		pattern:       r'/favorite_group(?:s|/show)/(\d+)'
		example:       'https://danbooru.donmai.us/favorite_groups/12345'
		new:           fn () Site {
			return &DanbooruFavgroup{}
		}
	},
	Class{
		...site
		name:        'DanbooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     r'/post(?:s|/show)/(\d+)'
		example:     'https://danbooru.donmai.us/posts/12345'
		new:         fn () Site {
			return &DanbooruPost{}
		}
	},
	Class{
		...site
		name:         'DanbooruMediaassetExtractor'
		subcategory:  'media-asset'
		filename_fmt: '{category}_ma{id}_{filename}.{extension}'
		archive_fmt:  'm{id}'
		pattern:      r'/media_assets/(\d+)'
		example:      'https://danbooru.donmai.us/media_assets/12345'
		new:          fn () Site {
			return &DanbooruMediaasset{}
		}
	},
	Class{
		...site
		name:          'DanbooruPopularExtractor'
		subcategory:   'popular'
		directory_fmt: ['{category}', 'popular', '{scale}', '{date}']
		archive_fmt:   'P_{scale[0]}_{date}_{id}'
		pattern:       r'/(?:explore/posts/)?popular(?:\?([^#]*))?'
		example:       'https://danbooru.donmai.us/explore/posts/popular'
		new:           fn () Site {
			return &DanbooruPopular{}
		}
	},
	Class{
		...site
		name:        'DanbooruArtistExtractor'
		subcategory: 'artist'
		pattern:     r'/artists/(\d+)'
		example:     'https://danbooru.donmai.us/artists/12345'
		new:         fn () Site {
			return &DanbooruArtist{}
		}
	},
	Class{
		...site
		name:        'DanbooruArtistSearchExtractor'
		subcategory: 'artist-search'
		pattern:     r'/artists/?\?([^#]+)'
		example:     'https://danbooru.donmai.us/artists?QUERY'
		new:         fn () Site {
			return &DanbooruArtistSearch{}
		}
	},
]

// DanbooruSite is a site whose items() is danbooru.items().
pub interface DanbooruSite {
	Site
mut:
	metadata() !Value
	posts(emit Emit) !
}

// ArtistSite is a site whose items() is danbooru.items_artists().
pub interface ArtistSite {
	Site
mut:
	artists(emit Emit) !
}

// DanbooruExtractor is embedded in the struct of a Danbooru site.
pub struct DanbooruExtractor {
	extractor.Extractor
pub mut:
	page_limit int = 1000
	page_start Value // the number of the first page, or None
	per_page   int = 200
	ugoira     bool
	external   bool
	includes   string // '' for no additional metadata
	threshold  int
	post_ids   Value // of a pool or a favorite group
	// what the pages of e621 need: more parameters, and its _get_verified() with the option for it
	params_extra Value
	get_verified ?fn (ids string) !Value
}

pub fn (mut x DanbooruExtractor) init() ! {
	x.ugoira = x.config('ugoira', v(false)).truthy()
	x.external = x.config('external', v(false)).truthy()

	threshold := x.config('threshold')
	if threshold.is_int() {
		x.threshold = if threshold.int() < 1 { 1 } else { int(threshold.int()) }
	} else {
		x.threshold = x.per_page - 20
	}

	username, api_key := x.get_auth_info()!
	if username != '' {
		x.log.debug("Using HTTP Basic Auth for account '${username}'")
		authorization := util.basic_auth(username, api_key.str())
		x.session.auth = fn [authorization] (mut req http.Prepared) ! {
			req.headers.set('Authorization', authorization)
		}
	}
}

pub fn (mut x DanbooruExtractor) import_blacklist() !Value {
	x.log.info('Importing account blacklist')
	profile := x.request_json(x.root + '/profile.json')!
	return v(text.splitlines(profile.at('blacklisted_tags')!.as_str('splitlines')!))
}

pub fn (mut x DanbooruExtractor) skip_files(num int) !int {
	mut pages := num / x.per_page
	if pages >= x.page_limit {
		pages = x.page_limit - 1
	}
	x.page_start = v(pages + 1)
	return pages * x.per_page
}

pub fn (mut x DanbooruExtractor) skip_posts(num int) !int {
	return x.skip_files(num)!
}

// items is DanbooruExtractor.items().
pub fn items(mut s DanbooruSite, mut x DanbooruExtractor) ! {
	// 'includes' initialization must be done here and not in 'init()'
	// or it'll cause an exception with e621 when 'metadata' is enabled
	includes := x.config('metadata')
	if includes.truthy() {
		x.includes = if includes.is_list() {
			includes.join(',')
		} else if includes.is_str() {
			includes.s
		} else {
			'artist_commentary,children,notes,parent,uploader'
		} + ',id'
	}

	// remove session cookie when API key is present
	// https://github.com/danbooru/danbooru/commit/ebc1ee6b46d6b34ddbcbca223f58699a939a3f6c
	if x.session.auth != none && x.cookies.len() > 0 {
		name := x.config_instance('cookies-session', v('_danbooru2_session')).str()
		cookies_domain := x.config_instance('cookies-domain')
		domain := if !cookies_domain.is_none() {
			cookies_domain.str()
		} else if x.root.count('.') > 1 {
			x.root[x.root.index('.') or { 0 }..]
		} else {
			x.root.all_after('//')
		}
		if x.cookies.remove(domain, '/', name) {
			x.log.debug("Removed '${name}' cookie")
		}
	}

	data := s.metadata()!
	s.posts(fn [mut x, data] (post Value) ! {
		mut url := post.at('file_url') or {
			if value.error_name(err) != 'KeyError' {
				return err
			}
			if x.external {
				source := post.at('source')!
				if source.truthy() {
					post.update(data)
					x.yield_directory(post)!
					x.yield_queue(source.str(), post)!
				}
			}
			return
		}

		text.nameext_from_url(if url.is_str() { url.s } else { '' }, post)
		post.set('date', dt.parse_iso(post.at('created_at')!))

		for category in ['', '_artist', '_character', '_copyright', '_general', '_meta'] {
			tag_string := post.at('tag_string' + category)!
			post.set('tags' + category, if tag_string.truthy() {
				v(tag_string.as_str('split')!.split(' '))
			} else {
				new_list()
			})
		}

		if post.get('extension').str() == 'zip' {
			if x.ugoira {
				post.set('_ugoira_original', false)
				frames := x.ugoira_frames(post)!
				post.set('_ugoira_frame_data', frames)
				post.set('frames', frames)
				post.set('_http_adjust_extension', false)
			} else {
				url = post.at('large_file_url')!
				post.set('extension', 'webm')
			}
		}

		if url.idx(0)!.str() == '/' {
			url = v(if url.idx(1)!.str() == '/' { 'https:' + url.s } else { x.root + url.s })
		}

		post.update(data)
		x.yield_directory(post)!
		x.yield_url(url.str(), post)!
	})!
}

// items_artists is DanbooruExtractor.items_artists(). `tag_extractor` is the class for the posts of
// an artist.
pub fn items_artists(mut s ArtistSite, tag_extractor string) ! {
	mut x := s.base()
	s.artists(fn [mut x, tag_extractor] (artist Value) ! {
		artist.set('_extractor', tag_extractor)
		url := '${x.root}/posts?tags=${text.quote(artist.at('name')!.str())}'
		x.yield_queue(url, artist)!
	})!
}

pub fn (mut x DanbooruExtractor) metadata() !Value {
	return value.none_
}

pub fn (mut x DanbooruExtractor) posts(emit Emit) ! {}

// pagination emits the posts of all pages. `prefix` is 'a' or 'b' to go on after or before the ID of
// the last post, or '' to count the pages.
pub fn (mut x DanbooruExtractor) pagination(endpoint string, params Value, prefix string, emit Emit) ! {
	url := x.root + endpoint
	params.update(x.params_extra)
	params.set('limit', x.per_page)
	params.set('page', x.page_start)

	mut first := true
	for {
		mut posts := x.request_json(url, params: params)!
		if posts.is_dict() {
			posts = posts.at('posts')!
		}

		if posts.truthy() {
			if x.includes != '' {
				ids := ids_of(posts)!
				params_meta := dict({
					'only':  v(x.includes)
					'limit': v(posts.len())
					'tags':  v('id:' + ids)
				})
				mut data := map[string]Value{}
				for meta in x.request_json(url, params: params_meta)!.iter()! {
					data[meta.at('id')!.hash_key()!] = meta
				}
				for post in posts.iter()! {
					id := post.at('id')!
					post.update(data[id.hash_key()!] or {
						return value.new_error('KeyError', id.repr())
					})
				}
			}

			if get_verified := x.get_verified {
				verified := get_verified(ids_of(posts)!)!
				for post in posts.iter()! {
					post.set('verified', verified.contains(post.at('id')!))
				}
			}

			if prefix == 'a' && !first {
				posts.reverse()
			}

			for post in posts.iter()! {
				emit(post)!
			}
		}

		if posts.len() < x.threshold {
			return
		}

		page := params.get('page')
		if prefix != '' {
			params.set('page', prefix + posts.idx(-1)!.at('id')!.str())
		} else if page.truthy() {
			params.set('page', page.int() + 1)
		} else {
			params.set('page', 2)
		}
		first = false
	}
}

// ids_of are the IDs of posts, for a search.
fn ids_of(posts Value) !string {
	mut ids := []string{}
	for post in posts.iter()! {
		ids << post.at('id')!.str()
	}
	return ids.join(',')
}

fn (mut x DanbooruExtractor) ugoira_frames(post Value) !Value {
	data := x.request_json('${x.root}/posts/${post.at('id')!}.json?only=media_metadata')!.at('media_metadata',
		'metadata')!

	mut ext := ''
	if data.has('Ugoira:FrameMimeType') {
		_, _, ext = text.rpartition(data.get('Ugoira:FrameMimeType').as_str('rpartition')!, '/')
		if ext == 'jpeg' {
			ext = 'jpg'
		}
	} else {
		_, _, ext = text.rpartition(data.at('ZIP:ZipFileName')!.as_str('rpartition')!, '.')
	}

	frames := new_list()
	for index, delay in data.at('Ugoira:FrameDelays')!.iter()! {
		frames.push(dict({
			'file':  v('${index:06}.${ext}')
			'delay': delay
		}))
	}
	return frames
}

// collection_posts emits the posts of a pool or favorite group.
pub fn (mut x DanbooruExtractor) collection_posts(cid string, ctype string, emit Emit) ! {
	mut reverse := false
	mut prefix := ''
	mut tags := ''

	order := x.config('order-posts')
	if !order.truthy() || order.str() in ['asc', 'pool', 'pool_asc', 'asc_pool'] {
		tags = 'ord${ctype}:${cid}'
	} else if order.str() in ['id', 'desc_id', 'id_desc'] {
		tags = '${ctype}:${cid}'
		prefix = 'b'
	} else if order.str() in ['desc', 'desc_pool', 'pool_desc'] {
		tags = 'ord${ctype}:${cid}'
		reverse = true
	} else if order.str() in ['asc_id', 'id_asc'] {
		tags = '${ctype}:${cid}'
		reverse = true
	} else {
		return value.new_error('UnboundLocalError',
			"local variable 'params' referenced before assignment")
	}
	params := dict({
		'tags': v(tags)
	})

	if reverse {
		x.log.info('Collecting posts of ${ctype} ${cid}')
		mut posts := collect(fn [mut x, params, prefix] (emit Emit) ! {
			x.pagination('/posts.json', params, prefix, emit)!
		})!
		posts.reverse_in_place()
		x.collection_enumerate(posts)!
		for post in posts {
			emit(post)!
		}
	} else {
		numbers := x.collection_numbers()!
		x.pagination('/posts.json', params, prefix, fn [numbers, emit] (post Value) ! {
			set_number(post, numbers)!
			emit(post)!
		})!
	}
}

// collection_metadata is the metadata of a pool or favorite group. `cname` is its name in URLs.
pub fn (mut x DanbooruExtractor) collection_metadata(cid string, ctype string, cname string) !Value {
	url := '${x.root}/${cname}s/${cid}.json'
	collection := x.request_json(url)!
	collection.set('name', collection.at('name')!.as_str('replace')!.replace('_', ' '))
	x.post_ids = if collection.has('post_ids') { collection.pop('post_ids') } else { new_list() }
	return dict({
		ctype: collection
	})
}

// collection_numbers are the positions of the posts of a collection, by their IDs.
fn (mut x DanbooruExtractor) collection_numbers() !map[string]int {
	mut pid_to_num := map[string]int{}
	for i, pid in x.post_ids.iter()! {
		pid_to_num[pid.hash_key()!] = i + 1
	}
	return pid_to_num
}

fn (mut x DanbooruExtractor) collection_enumerate(posts []Value) ! {
	numbers := x.collection_numbers()!
	for post in posts {
		set_number(post, numbers)!
	}
}

fn set_number(post Value, numbers map[string]int) ! {
	id := post.at('id')!
	post.set('num', numbers[id.hash_key()!] or { return value.new_error('KeyError', id.repr()) })
}

// DanbooruTag extracts danbooru posts from tag searches.
pub struct DanbooruTag {
	DanbooruExtractor
pub mut:
	tags_ string
}

fn (mut x DanbooruTag) items() ! {
	items(mut x, mut x.DanbooruExtractor)!
}

pub fn (mut x DanbooruTag) metadata() !Value {
	x.tags_ = text.unquote(x.group(-1).replace('+', ' '))
	return dict({
		'search_tags': v(x.tags_)
	})
}

pub fn (mut x DanbooruTag) posts(emit Emit) ! {
	mut prefix := 'b'
	for tag in text.split_ws(x.tags_) {
		if tag.starts_with('order:') {
			if tag == 'order:id' || tag == 'order:id_asc' {
				prefix = 'a'
			} else if tag == 'order:id_desc' {
				prefix = 'b'
			} else {
				prefix = ''
			}
		} else if ['id:', 'md5:', 'ordfav:', 'ordfavgroup:', 'ordpool:'].any(tag.starts_with(it)) {
			prefix = ''
			break
		}
	}

	x.pagination('/posts.json', dict({
		'tags': v(x.tags_)
	}), prefix, emit)!
}

// DanbooruRandom extracts a random danbooru post.
struct DanbooruRandom {
	DanbooruTag
}

fn (mut x DanbooruRandom) items() ! {
	items(mut x, mut x.DanbooruExtractor)!
}

fn (mut x DanbooruRandom) posts(emit Emit) ! {
	posts := x.request_json(x.root + '/posts/random.json',
		params: dict({
			'tags': if x.tags_ != '' { v(x.tags_) } else { value.none_ }
		})
	)!
	if posts.is_dict() {
		emit(posts)!
		return
	}
	for post in posts.iter()! {
		emit(post)!
	}
}

// DanbooruPool extracts Danbooru pools.
pub struct DanbooruPool {
	DanbooruExtractor
pub mut:
	pool_id string
}

fn (mut x DanbooruPool) items() ! {
	items(mut x, mut x.DanbooruExtractor)!
}

pub fn (mut x DanbooruPool) metadata() !Value {
	x.pool_id = x.group(-1)
	return x.collection_metadata(x.pool_id, 'pool', 'pool')!
}

fn (mut x DanbooruPool) posts(emit Emit) ! {
	x.collection_posts(x.pool_id, 'pool', emit)!
}

// DanbooruFavgroup extracts Danbooru favorite groups.
struct DanbooruFavgroup {
	DanbooruExtractor
}

fn (mut x DanbooruFavgroup) items() ! {
	items(mut x, mut x.DanbooruExtractor)!
}

fn (mut x DanbooruFavgroup) metadata() !Value {
	return x.collection_metadata(x.group(-1), 'favgroup', 'favorite_group')!
}

fn (mut x DanbooruFavgroup) posts(emit Emit) ! {
	x.collection_posts(x.group(-1), 'favgroup', emit)!
}

// DanbooruPost extracts single danbooru posts.
struct DanbooruPost {
	DanbooruExtractor
}

fn (mut x DanbooruPost) items() ! {
	items(mut x, mut x.DanbooruExtractor)!
}

fn (mut x DanbooruPost) posts(emit Emit) ! {
	url := '${x.root}/posts/${x.group(-1)}.json'
	post := x.request_json(url)!
	x.update_includes(post, url)!
	emit(post)!
}

// update_includes adds the additional metadata of the option 'metadata' to a post.
fn (mut x DanbooruExtractor) update_includes(post Value, url string) ! {
	if x.includes != '' {
		params := dict({
			'only': v(x.includes)
		})
		post.update(x.request_json(url, params: params)!)
	}
}

// DanbooruMediaasset extracts a danbooru media asset.
struct DanbooruMediaasset {
	DanbooruExtractor
}

fn (mut x DanbooruMediaasset) items() ! {
	items(mut x, mut x.DanbooruExtractor)!
}

fn (mut x DanbooruMediaasset) posts(emit Emit) ! {
	url := '${x.root}/media_assets/${x.group(-1)}.json'
	asset := x.request_json(url)!

	asset.set('file_url', asset.at('variants')!.idx(-1)!.at('url')!)
	for category in ['', '_artist', '_character', '_copyright', '_general', '_meta'] {
		asset.set('tag_string' + category, '')
	}

	x.update_includes(asset, url)!
	emit(asset)!
}

// DanbooruPopular extracts popular images from danbooru.
pub struct DanbooruPopular {
	DanbooruExtractor
pub mut:
	params Value
}

fn (mut x DanbooruPopular) items() ! {
	items(mut x, mut x.DanbooruExtractor)!
}

pub fn (mut x DanbooruPopular) metadata() !Value {
	params := text.parse_query(x.group(-1))
	x.params = params
	scale := params.get_or('scale', 'day').str()
	mut date := params.get('date').str()
	if !params.get('date').truthy() {
		date = isoformat(dt.today())
	}

	if scale == 'week' {
		day := dt.date_fromisoformat(date)!
		date = isoformat(day.add(dt.timedelta(days: -day.weekday()))!)
	} else if scale == 'month' {
		date = value.slice(date, 0, -3)
	}

	return dict({
		'date':  v(date)
		'scale': v(scale)
	})
}

fn (mut x DanbooruPopular) posts(emit Emit) ! {
	x.pagination('/explore/posts/popular.json', x.params, '', emit)!
}

// isoformat is date.isoformat().
fn isoformat(date value.DateTime) string {
	return date.isoformat('T').all_before('T')
}

// DanbooruArtist extracts danbooru artists.
pub struct DanbooruArtist {
	DanbooruExtractor
}

fn (mut x DanbooruArtist) items() ! {
	items_artists(mut x, 'DanbooruTagExtractor')!
}

pub fn (mut x DanbooruArtist) artists(emit Emit) ! {
	url := '${x.root}/artists/${x.group(-1)}.json'
	emit(x.request_json(url)!)!
}

// DanbooruArtistSearch extracts danbooru artist searches.
pub struct DanbooruArtistSearch {
	DanbooruExtractor
}

fn (mut x DanbooruArtistSearch) items() ! {
	items_artists(mut x, 'DanbooruTagExtractor')!
}

pub fn (mut x DanbooruArtistSearch) artists(emit Emit) ! {
	url := x.root + '/artists.json'
	params := text.parse_query(x.group(-1))
	mut page := text.parse_int(params.get('page'), 1)
	params.set('page', page)

	for {
		artists := x.request_json(url, params: params)!

		for artist in artists.iter()! {
			emit(artist)!
		}

		if artists.len() < 20 {
			return
		}
		page++
		params.set('page', page)
	}
}
