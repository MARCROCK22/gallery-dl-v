// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://pawchive.pw/
module pawchive

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { DateTime, Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?pawchive\.(?:pw|st)'

// site is what the classes have in common.
const site = Class{
	category:         'pawchive'
	directory_fmt:    ['{category}', '{service}', '{user}']
	filename_fmt:     '{id}_{title[:180]}_{num:>02}_{filename[:180]}.{extension}'
	archive_fmt:      '{service}_{user}_{id}_{num}'
	root:             'https://pawchive.pw'
	cookies_domain:   '.pawchive.pw'
	useragent:        util.useragent_gallerydl
	request_interval: '1.0'
}

pub const classes = [
	Class{
		...site
		name:        'PawchiveUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/([^/?#]+)/user/([^/?#]+)/?(?:\?([^#]+))?(?:$|\?|#)'
		example:     'https://pawchive.pw/SERVICE/user/12345'
		new:         fn () Site {
			return &PawchiveUser{}
		}
	},
	Class{
		...site
		name:        'PawchivePostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/([^/?#]+)/user/([^/?#]+)/post/([^/?#]+)(/revisions?(?:/(\d*))?)?'
		example:     'https://pawchive.pw/SERVICE/user/12345/post/12345'
		new:         fn () Site {
			return &PawchivePost{}
		}
	},
	Class{
		...site
		name:        'PawchivePostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + r'/posts(?:/?\?([^#]+))?'
		example:     'https://pawchive.pw/posts'
		new:         fn () Site {
			return &PawchivePosts{}
		}
	},
	Class{
		...site
		name:        'PawchiveFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     base_pattern + r'/(?:account/)?favorites(?:/?\?([^#]+))?'
		example:     'https://pawchive.pw/favorites'
		new:         fn () Site {
			return &PawchiveFavorite{}
		}
	},
	Class{
		...site
		name:        'PawchiveArtistsExtractor'
		subcategory: 'artists'
		pattern:     base_pattern + r'/artists(?:\?([^#]+))?'
		example:     'https://pawchive.pw/artists'
		new:         fn () Site {
			return &PawchiveArtists{}
		}
	},
]

const find_hash = re.re('/[0-9a-f]{2,4}/[0-9a-f]{2}/([0-9a-f]{64})')

const find_inline = re.re(r'src="(?:https?://(?:pawchive\.(?:pw|st)))?(/inline/[^"]+' +
	r'|/[0-9a-f]{2,4}/[0-9a-f]{2}/[0-9a-f]{64}\.[^"]+)')

// Pawchive is the base of the pawchive extractors.
struct Pawchive {
	extractor.Extractor
mut:
	root_dl           string       = 'https://file.pawchive.pw'
	api               &PawchiveAPI = unsafe { nil }
	revisions         bool
	revisions_unique  bool
	revisions_reverse bool
	deferred          bool
	deferred_only     bool
	offset            i64
}

// PostSite is a site whose items() is post_items().
interface PostSite {
	Site
mut:
	pawchive() &Pawchive
	posts(emit Emit) !
}

fn (mut x Pawchive) pawchive() &Pawchive {
	return unsafe { &x }
}

fn (mut x Pawchive) init() ! {
	domain := x.config('domain')
	if domain.truthy() {
		x.root = if domain == v('auto') {
			text.root_from_url(x.url)
		} else {
			text.ensure_http_scheme(domain.str())
		}
		lhs, sep, rhs := text.partition(x.root, '://')
		x.root_dl = '${lhs}${sep}file.${rhs}'
		x.cookies_domain = '.' + rhs
	}

	revisions := x.config('revisions')
	if revisions.truthy() {
		x.revisions = true
		x.revisions_unique = revisions == v('unique')
	}
	order := x.config('order-revisions')
	x.revisions_reverse = order.truthy() && order.idx(0)!.str() in ['r', 'a']

	deferred := x.config('deferred', v(true))
	if deferred.truthy() {
		x.deferred = true
		x.deferred_only = deferred == v('only')
	}

	x.api = new_api(mut x)
}

// post_items is PawchiveExtractor.items().
fn post_items(mut s PostSite) ! {
	mut x := s.pawchive()
	generators := build_file_generators(x.config('files'))!
	archives := x.config('archives').truthy()
	archives_dict := x.config('archives-format').str() in ['dict', 'object']
	comments := x.config('comments').truthy()
	previews := x.config('previews').truthy()
	original := x.config('original', v(true)).truthy()
	metadata := x.config('metadata', v(true)).truthy()
	creator_info := new_dict()
	root_thmb := x.root.replace('://', '://img.') + '/thumbnail/data'

	option := x.config('duplicates')
	duplicates := if !option.truthy() {
		[]string{}
	} else if option.is_str() {
		option.s.split(',')
	} else if option.is_list() {
		option.strings()
	} else {
		['file', 'attachment', 'inline']
	}

	headers := v({
		// prevent files from being sent with gzip compression
		'Accept-Encoding': 'identity'
		// prevent '403 Forbidden' errors
		'User-Agent':      util.useragent_gallerydl
	})

	yield_post := fn [mut x, generators, archives, archives_dict, comments, previews, original, metadata, creator_info, root_thmb, duplicates, headers] (post Value) ! {
		service := post.at('service')!.str()
		creator_id := post.at('user')!.str()
		post_id := post.at('id')!.str()
		headers.set('Referer', '${x.root}/${service}/user/${creator_id}/post/${post_id}')
		post.set('_http_headers', headers)
		post.set('date',
			parse_datetime(post.get('published').or_(post.get('added')).or_(v('')))!)

		mut warning := true
		if !post.get_or('has_full', true).truthy() {
			warning = false
			x.log.warning("${post_id}: Incomplete/Missing file import ('${post.get('preview_state')}')")
		}

		if metadata {
			key := '${service}_${creator_id}'
			if !creator_info.has(key) {
				creator_info.set(key, x.api.creator_profile(service, creator_id) or {
					if !exception.is_a(err, .http) {
						return err
					}
					x.log.warning("${service}/${creator_id}/${post_id}: 'Creator not found'")
					util.none_
				})
			}
			creator := creator_info.at(key)!

			post.set('user_profile', creator)
			post.set('username', creator.at('name')!)
		}

		if comments {
			cmts := x.api.creator_post_comments(service, creator_id, post_id)!
			post.set('comments', cmts)
			if !cmts.is_list() {
				x.log.debug('${creator_id}/${post_id}: ${cmts}')
				post.set('comments', value.tuple([]))
			}
		}

		tags := post.get('tags')
		if !tags.truthy() {
			post.set('tags', value.tuple([]))
		} else if tags.is_str() {
			post.set('tags', value.slice(tags.s, 1, -1).replace('"', '').split(','))
		}

		mut files := []Value{}
		mut hashes := map[string]bool{}
		post_archives := if archives_dict { new_dict() } else { new_list() }
		post.set('archives', post_archives)

		for generator in generators {
			for file in x.files_of(generator, post)! {
				if !file.has('path') {
					if file.get('deferred').truthy() {
						x.log.info("${post_id}: Skipping ${file.get('name')} ('deferred')")
					} else if warning {
						warning = false
						x.log.debug(file.str())
						x.log.warning('${post_id}: Incomplete import')
					}
					continue
				}
				mut path := file.at('path')!.to_str()!

				if path.contains('\\') {
					path = path.replace('\\', '/')
					file.set('path', path)
				}

				if !file.has('url') {
					if path == '' {
						return value.new_error('IndexError', 'string index out of range')
					}
					file.set('url', if path[0] == `/` {
						'${file.get('server').or_(v(x.root_dl))}/data${path}'
					} else {
						path
					})
				}

				mut hash := ''
				if m := find_hash.match_(path) {
					hash = m.group(1)
					file.set('hash', hash)
					type_ := file.at('type')!.str()
					if type_ !in duplicates && hash in hashes {
						x.log.debug('Skipping ${type_} ${path} (duplicate)')
						continue
					}
					hashes[hash] = true
				} else {
					file.set('hash', '')
				}

				name := file.get('name')
				mut ext := ''
				if name.truthy() {
					text.nameext_from_name(name.str(), file)
					ext = text.ext_from_url(path)
					if !file.at('extension')!.truthy() {
						file.set('extension', ext)
					}
				} else {
					text.nameext_from_url(path, file)
					ext = file.at('extension')!.str()
				}

				if ext in util.exts_archive
					|| (ext == 'bin' && file.at('extension')!.str() in util.exts_archive) {
					file.set('type', 'archive')
					archive := x.archive(post, file, hash, archives)!
					if archives_dict {
						post_archives.set(hash, archive)
					} else {
						post_archives.push(archive)
					}
				}

				file.set('file_id', file.pop('id'))
				files << file
			}
		}

		post.set('count', files.len)
		x.yield_directory(post)!
		if !original {
			for i, file in files {
				post.set('num', i + 1)
				path := file.at('path')!.str()
				if file.at('extension')!.str() in util.exts_image {
					file.set('extension', 'webp')
					post.update(file)
					post.set('original', false)
					x.yield_url(root_thmb + path, post)!
				} else {
					x.log.warning('${post_id}: Skipping ${value.slice(path, 7)}')
				}
			}
		} else if post.get('deferred').truthy() && x.deferred_only {
			mut num := 0
			for file in files {
				if !file.get('deferred').truthy() {
					continue
				}
				num++
				file.set('num', num)
				file.set('original', true)
				post.update(file)
				x.yield_url(file.at('url')!.str(), post)!
			}
		} else {
			for i, file in files {
				post.set('num', i + 1)
				path := file.at('path')!.str()
				mut url := ''
				if !file.get('preview_only').truthy() || file.get('deferred').truthy() {
					url = file.at('url')!.str()
					file.set('original', true)
					if previews && file.at('extension')!.str() in util.exts_image {
						file.set('_fallback', value.tuple([v(root_thmb + path)]))
					}
				} else if previews {
					url = root_thmb + path
					file.set('extension', 'webp')
					file.set('original', false)
				} else {
					x.log.info("${post_id}: Skipping ${value.slice(path, 7)} ('preview only')")
					continue
				}
				post.update(file)
				x.yield_url(url, post)!
				post.delete('_fallback')
			}
		}
	}

	max_posts := x.max_posts()!
	mut posts := i64(0)
	s.posts(fn [mut x, yield_post, max_posts, mut posts] (post Value) ! {
		if x.revisions {
			for rev in x.revisions_post(post)! {
				yield_post(rev)!
			}
		} else {
			yield_post(post)!
		}

		posts++
		if max_posts > 0 && posts >= max_posts {
			return value.stop_iteration()
		}
	}) or { value.stopped(err)! }
}

// max_posts is the option 'max-posts', and 0 for all posts.
fn (x &Pawchive) max_posts() !i64 {
	option := x.config('max-posts')
	if !option.truthy() {
		return 0
	}
	if !(option.is_int() || option.is_bool()) || option.int() < 0 {
		return value.new_error('ValueError',
			'Stop argument for islice() must be None or an integer: 0 <= x <= sys.maxsize.')
	}
	return option.int()
}

// archive has the metadata of an archive file.
fn (mut x Pawchive) archive(post Value, file Value, hash string, request bool) !Value {
	if !request {
		return file.copy()
	}
	return x.request_archive(file, hash) or {
		x.log.warning("${post.at('id')!}: Failed to retrieve archive metadata of '${file.get('name')}' (${exception.name(err)}: ${err.msg()})")
		file.copy()
	}
}

fn (mut x Pawchive) request_archive(file Value, hash string) !Value {
	archive := x.api.file(hash)!
	if !archive.is_dict() {
		return no_attribute(archive, 'update')
	}
	archive.update(file)
	return archive
}

fn no_attribute(x Value, name string) IError {
	return value.new_error('AttributeError', "'${x.type_name()}' object has no attribute '${name}'")
}

fn (mut x Pawchive) skip_posts(num int) !int {
	x.offset += num / 50 * 50
	return num % 50
}

// Generator is what gets the files of a post.
enum Generator {
	file
	attachments
	inline
}

fn (mut x Pawchive) files_of(generator Generator, post Value) ![]Value {
	return match generator {
		.file { x.extract_file(post)! }
		.attachments { x.extract_attachments(post)! }
		.inline { extract_inline(post) }
	}
}

fn (mut x Pawchive) extract_file(post Value) ![]Value {
	file := post.at('file')!
	if !file.truthy() || !file.has('path') {
		return []
	}
	file.set('type', 'file')
	x.extract_deferred(post, file)!
	return [file]
}

fn (mut x Pawchive) extract_attachments(post Value) ![]Value {
	attachments := post.at('attachments')!.iter()!
	for file in attachments {
		file.set('type', 'attachment')
		x.extract_deferred(post, file)!
	}
	return attachments
}

fn (mut x Pawchive) extract_deferred(post Value, file Value) ! {
	temp_url := file.get('temp_url')
	if !x.deferred {
		if temp_url.truthy() {
			file.set('deferred', true)
			post.set('deferred', true)
		}
	} else if temp_url.truthy() {
		file.set('deferred', true)
		post.set('deferred', true)
		url := temp_url.str()
		if text.ext_from_url(url) == 'm3u8' {
			file.set('url', 'ytdl:' + url)
			file.set('_ytdl_manifest', 'hls')
			file.set('_ytdl_manifest_headers', post.at('_http_headers')!)
		} else {
			file.set('url', url)
		}
		if !file.has('path') {
			file.set('path', url)
		}
	} else if file.get('deferred').truthy() {
		file.set('deferred', false)
		x.log.debug("${post.at('id')!}: Missing 'deferred' file link (${file.get('name').or_(file.get('path'))})")
	}
}

fn extract_inline(post Value) []Value {
	return find_inline.findall(post.get('content').or_(v('')).str()).map(v({
		'path': it
		'name': it
		'type': 'inline'
	}))
}

fn build_file_generators(filetypes Value) ![]Generator {
	if filetypes.is_none() {
		return [.file, .attachments, .inline]
	}
	names := if filetypes.is_str() {
		filetypes.s.split(',').map(v(it))
	} else {
		filetypes.iter()!
	}
	mut generators := []Generator{}
	for name in names {
		generators << match name.str() {
			'file' { Generator.file }
			'attachments' { Generator.attachments }
			'inline' { Generator.inline }
			else { return value.new_error('KeyError', name.repr()) }
		}
	}
	return generators
}

fn parse_datetime(date_string Value) !DateTime {
	return dt.parse_iso(value.slice(date_string.to_str()!, 0, 19))
}

fn (mut x Pawchive) revisions_get(post Value) !Value {
	return x.api.creator_post_revisions(post.at('service')!.str(), post.at('user')!.str(),
		post.at('id')!.str())!
}

fn (mut x Pawchive) revisions_post(post Value) ![]Value {
	revs := x.revisions_get(post)!

	post.set('revision_id', 0)
	if !revs.truthy() {
		post.set('revision_hash', revision_hash(post)!)
		post.set('revision_index', 1)
		post.set('revision_count', 1)
		return [post]
	}

	if !revs.is_list() {
		return no_attribute(revs, 'insert')
	}
	revs.insert(0, post)
	for rev in revs.arr() {
		rev.set('revision_hash', revision_hash(rev)!)
	}

	mut list := revs.arr()
	if x.revisions_unique {
		mut uniq := []Value{}
		mut last := value.none_
		for rev in list {
			hash := rev.at('revision_hash')!
			if last != hash {
				last = hash
				uniq << rev
			}
		}
		list = uniq.clone()
	}

	return x.number_revisions(list)
}

fn (mut x Pawchive) revisions_all(post Value) ![]Value {
	post.set('revision_id', 0)
	revs := x.revisions_get(post)!
	if !revs.is_list() {
		return no_attribute(revs, 'insert')
	}
	revs.insert(0, post)

	for rev in revs.arr() {
		rev.set('revision_hash', revision_hash(rev)!)
	}

	return x.number_revisions(revs.arr())
}

// number_revisions sets the index and count of revisions, and gives them in the order of the options.
fn (x &Pawchive) number_revisions(revs []Value) []Value {
	for i, rev in revs {
		rev.set('revision_index', revs.len - i)
		rev.set('revision_count', revs.len)
	}
	return if x.revisions_reverse { revs.reverse() } else { revs }
}

fn revision_hash(revision Value) !string {
	rev := new_dict()
	for key in ['id', 'user', 'service', 'title', 'content', 'embed', 'published', 'edited', 'captions',
		'tags'] {
		rev.set(key, revision.get(key))
	}
	rev.set('file', nameless(revision.at('file')!)!)
	attachments := new_list()
	for a in revision.at('attachments')!.iter()! {
		attachments.push(nameless(a)!)
	}
	rev.set('attachments', attachments)
	return util.sha1(util.json_dumps(rev))
}

// nameless is a copy of a file without its name.
fn nameless(file Value) !Value {
	if !file.is_dict() {
		return no_attribute(file, 'copy')
	}
	f := file.copy()
	f.delete('name')
	return f
}

// expand is `emit` for posts, or a function that gives it all of their data with a request for each of them.
fn (mut x Pawchive) expand(emit Emit) Emit {
	if !x.config('expand').truthy() && x.config('endpoint').str() !in ['posts+', 'legacy+'] {
		return emit
	}
	return fn [mut x, emit] (post Value) ! {
		emit(x.api.creator_post(post.at('service')!.str(), post.at('user')!.str(), post.at('id')!.str())!)!
	}
}

// PawchiveUser is for all posts from a pawchive user listing.
struct PawchiveUser {
	Pawchive
}

fn (mut x PawchiveUser) setup() ! {
	x.set_category(x.cls.category, x.group(0))
}

fn (mut x PawchiveUser) items() ! {
	post_items(mut x)!
}

fn (mut x PawchiveUser) posts(emit Emit) ! {
	service, creator_id := x.group(0), x.group(1)
	params := text.parse_query(x.group(2))

	x.api.creator_posts(service, creator_id, params.get('o'), params.get('q'), params.get('tag'),
		x.expand(emit))!
}

// PawchivePost is for a single pawchive post.
struct PawchivePost {
	Pawchive
}

fn (mut x PawchivePost) setup() ! {
	x.set_category(x.cls.category, x.group(0))
}

fn (mut x PawchivePost) items() ! {
	post_items(mut x)!
}

fn (mut x PawchivePost) posts(emit Emit) ! {
	revision_id := x.group(4)
	post := x.api.creator_post(x.group(0), x.group(1), x.group(2))!
	if x.group(3) == '' {
		emit(post)!
		return
	}

	x.revisions = false
	revs := x.revisions_all(post)!
	if revision_id == '' {
		for rev in revs {
			emit(rev)!
		}
		return
	}

	for rev in revs {
		if rev.at('revision_id')!.str() == revision_id {
			emit(rev)!
			return
		}
	}
	return exception.not_found('revision')
}

// PawchivePosts is for pawchive post listings.
struct PawchivePosts {
	Pawchive
}

fn (mut x PawchivePosts) items() ! {
	post_items(mut x)!
}

fn (mut x PawchivePosts) posts(emit Emit) ! {
	params := text.parse_query(x.group(0))
	x.api.posts(params.get('o'), params.get('q'), params.get('tag'), x.expand(emit))!
}

// PawchiveFavorite is for pawchive favorites.
struct PawchiveFavorite {
	Pawchive
}

fn (mut x PawchiveFavorite) items() ! {
	x.login()!

	params := text.parse_query(x.group(0))
	type_ := params.get('type').or_(x.config('favorites')).or_(v('artist')).str()

	sort := params.get('sort')
	order := params.get('order').or_(v('desc')).str()

	if type_ == 'artist' {
		users := x.api.account_favorites('artist')!
		x.queue_users(sorted(users, sort.or_(v('updated')).str(), order == 'desc')!)!
	} else if type_ == 'post' {
		posts := x.api.account_favorites('post')!
		for post in sorted(posts, sort.or_(v('faved_seq')).str(), order == 'desc')! {
			post.set('_extractor', 'PawchivePostExtractor')
			url := '${x.root}/${post.at('service')!}/user/${post.at('user')!}/post/${post.at('id')!}'
			x.yield_queue(url, post)!
		}
	}
}

// sorted sorts dicts by the value that they have for a key.
fn sorted(items Value, key string, reverse bool) ![]Value {
	return expr.sort_values(items.iter()!, value.func('key', fn [key] (args []Value) !Value {
		return args[0].at(key)!.or_(util.none_)
	}), reverse)!
}

fn (mut x Pawchive) queue_users(users []Value) ! {
	for user in users {
		user.set('_extractor', 'PawchiveUserExtractor')
		url := '${x.root}/${user.at('service')!}/user/${user.at('id')!}'
		x.yield_queue(url, user)!
	}
}

fn (mut x PawchiveFavorite) login() ! {
	username, password := x.get_auth_info()!
	if username != '' {
		x.cookies_update(x.cache('pawchive._login_impl-${username}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		},
			exp: 3650 * 86400
			mem: false
		)!)
	}
}

fn (mut x PawchiveFavorite) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	url := x.root + '/account/login'
	data := v({
		'username': username
		'password': password
	})

	response := x.request(url, method: 'POST', data: data, fatal: .no)!
	if response.status >= 400 || response.history.len == 0 {
		return exception.authentication('"Username or password is incorrect"')
	}

	return extractor.cookie_dict(response.history[0].cookies)
}

// PawchiveArtists is for pawchive artists.
struct PawchiveArtists {
	Pawchive
}

fn (mut x PawchiveArtists) items() ! {
	mut users := x.api.creators()!
	params := text.parse_query(x.group(0))

	if params.get('service').truthy() {
		service := v(text.lower(params.get('service').str()))
		list := new_list()
		for user in users.iter()! {
			if user.at('service')! == service {
				list.push(user)
			}
		}
		users = list
	}

	if params.get('q').truthy() {
		q := text.lower(params.get('q').str())
		list := new_list()
		for user in users.iter()! {
			if text.lower(user.at('name')!.as_str('lower')!).contains(q) {
				list.push(user)
			}
		}
		users = list
	}

	sort := params.get('sort_by').or_(v('favorited')).str()
	order := params.get('order').or_(v('desc')).str()
	x.queue_users(sorted(users, sort, order != 'asc')!)!
}

// PawchiveAPI is an interface for the Pawchive API.
//
// https://pawchive.pw/api/swagger_schema
@[heap]
struct PawchiveAPI {
	root string
mut:
	extractor &Pawchive
}

fn new_api(mut x Pawchive) &PawchiveAPI {
	return &PawchiveAPI{
		extractor: x.pawchive()
		root:      x.root + '/api'
	}
}

fn (mut a PawchiveAPI) posts(offset Value, query Value, tags Value, emit Emit) ! {
	endpoint := '/v1/posts'
	params := dict({
		'q':   query
		'o':   offset
		'tag': tags
	})
	a.pagination(endpoint, params, emit)!
}

fn (mut a PawchiveAPI) file(file_hash string) !Value {
	endpoint := '/v1/search_hash/' + file_hash
	return a.call(endpoint)!
}

fn (mut a PawchiveAPI) creators() !Value {
	endpoint := '/v1/creators'
	return a.call(endpoint)!
}

fn (mut a PawchiveAPI) creator_posts(service string, creator_id string, offset Value, query Value, tags Value, emit Emit) ! {
	endpoint := '/v1/${service}/user/${creator_id}'
	params := dict({
		'o':   offset
		'tag': tags
		'q':   query
	})
	a.pagination(endpoint, params, emit)!
}

fn (mut a PawchiveAPI) creator_announcements(service string, creator_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/announcements'
	return a.call(endpoint)!
}

fn (mut a PawchiveAPI) creator_dms(service string, creator_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/dms'
	return a.call(endpoint)!
}

fn (mut a PawchiveAPI) creator_fancards(service string, creator_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/fancards'
	return a.call(endpoint)!
}

fn (mut a PawchiveAPI) creator_post(service string, creator_id string, post_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/post/${post_id}'
	return a.call(endpoint)!
}

fn (mut a PawchiveAPI) creator_post_comments(service string, creator_id string, post_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/post/${post_id}/comments'
	return a.call(endpoint, fatal: .no)!
}

fn (mut a PawchiveAPI) creator_post_revisions(service string, creator_id string, post_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/post/${post_id}/revisions'
	return a.call(endpoint, fatal: .no)!
}

fn (mut a PawchiveAPI) creator_profile(service string, creator_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/profile'
	return a.call(endpoint)!
}

fn (mut a PawchiveAPI) creator_links(service string, creator_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/links'
	return a.call(endpoint)!
}

fn (mut a PawchiveAPI) creator_tags(service string, creator_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/tags'
	return a.call(endpoint)!
}

fn (mut a PawchiveAPI) account_favorites(type_ string) !Value {
	endpoint := '/v1/account/favorites'
	params := v({
		'type': type_
	})
	return a.call(endpoint, params: params)!
}

@[params]
struct CallArgs {
	params  Value
	headers Value
	fatal   extractor.Fatal
}

fn (mut a PawchiveAPI) call(endpoint string, c CallArgs) !Value {
	return a.extractor.request_json(a.root + endpoint,
		params:   c.params
		headers:  c.headers
		encoding: 'utf-8'
		fatal:    c.fatal
	)!
}

@[params]
struct PaginationArgs {
	batch i64 = 50
	key   string // of the posts; '' when they are the response itself
}

fn (mut a PawchiveAPI) pagination(endpoint string, params Value, emit Emit, p PaginationArgs) ! {
	mut offset := text.parse_int(params.get('o')) + a.extractor.offset
	// Python's remainder is never negative
	offset -= ((offset % p.batch) + p.batch) % p.batch
	params.set('o', offset)

	for {
		mut data := a.call(endpoint, params: params)!

		if p.key != '' {
			data = data.get(p.key)
		}
		if !data.truthy() {
			return
		}
		for post in data.iter()! {
			emit(post)!
		}

		if data.len() < p.batch {
			return
		}
		offset += p.batch
		params.set('o', offset)
	}
}
