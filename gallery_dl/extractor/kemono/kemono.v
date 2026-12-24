// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://kemono.cr/
module kemono

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.extractor { Class, Site }
import gallery_dl.http
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { DateTime, Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.|beta\.)?(kemono|coomer)\.(cr|s[tu]|party)'

// site is what the classes have in common.
const site = Class{
	category:       'kemono'
	directory_fmt:  ['{category}', '{service}', '{user}']
	filename_fmt:   '{id}_{title[:180]}_{num:>02}_{filename[:180]}.{extension}'
	archive_fmt:    '{service}_{user}_{id}_{num}'
	root:           'https://kemono.cr'
	cookies_domain: '.kemono.cr'
}

pub const classes = [
	Class{
		...site
		name:        'KemonoUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/([^/?#]+)/user/([^/?#]+)/?(?:\?([^#]+))?(?:$|\?|#)'
		example:     'https://kemono.cr/SERVICE/user/12345'
		new:         fn () Site {
			return &KemonoUser{}
		}
	},
	Class{
		...site
		name:        'KemonoPostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + r'/posts()()(?:/?\?([^#]+))?'
		example:     'https://kemono.cr/posts'
		new:         fn () Site {
			return &KemonoPosts{}
		}
	},
	Class{
		...site
		name:        'KemonoPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/([^/?#]+)/user/([^/?#]+)/post/([^/?#]+)(/revisions?(?:/(\d*))?)?'
		example:     'https://kemono.cr/SERVICE/user/12345/post/12345'
		new:         fn () Site {
			return &KemonoPost{}
		}
	},
	Class{
		...site
		name:          'KemonoDiscordExtractor'
		subcategory:   'discord'
		directory_fmt: ['{category}', 'discord', '{server_id} {server}', '{channel_id} {channel}']
		filename_fmt:  '{id}_{num:>02}_{filename}.{extension}'
		archive_fmt:   'discord_{server_id}_{id}_{num}'
		pattern:       base_pattern + r'/discord/server/(\d+)[/#](?:channel/)?(\d+)'
		example:       'https://kemono.cr/discord/server/12345/12345'
		new:           fn () Site {
			return &KemonoDiscord{}
		}
	},
	Class{
		...site
		name:        'KemonoDiscordServerExtractor'
		subcategory: 'discord-server'
		pattern:     base_pattern + r'/discord/server/(\d+)'
		example:     'https://kemono.cr/discord/server/12345'
		new:         fn () Site {
			return &KemonoDiscordServer{}
		}
	},
	Class{
		...site
		name:        'KemonoFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     base_pattern + r'/(?:account/)?favorites()()(?:/?\?([^#]+))?'
		example:     'https://kemono.cr/account/favorites/artists'
		new:         fn () Site {
			return &KemonoFavorite{}
		}
	},
	Class{
		...site
		name:        'KemonoArtistsExtractor'
		subcategory: 'artists'
		pattern:     base_pattern + r'/artists(?:\?([^#]+))?'
		example:     'https://kemono.cr/artists'
		new:         fn () Site {
			return &KemonoArtists{}
		}
	},
]

const hash_pattern = '/[0-9a-f]{2}/[0-9a-f]{2}/([0-9a-f]{64})'

const find_hash = re.re(hash_pattern)

const find_inline = re.re(r'src="(?:https?://(?:kemono\.cr|coomer\.st))?(/inline/[^"]+' +
	r'|/[0-9a-f]{2}/[0-9a-f]{2}/[0-9a-f]{64}\.[^"]+)')

// Kemono is the base of the kemono extractors.
struct Kemono {
	extractor.Extractor
mut:
	api               &KemonoAPI = unsafe { nil }
	revisions         Value
	revisions_unique  bool
	revisions_reverse bool
}

// PostSite is a site whose items() is post_items().
interface PostSite {
	Site
mut:
	kemono() &Kemono
	posts(emit Emit) !
}

fn (mut x Kemono) kemono() &Kemono {
	return unsafe { &x }
}

fn (mut x Kemono) setup() ! {
	x.setup_as(x.cls.subcategory)
}

// setup_as is KemonoExtractor.__init__() with a subcategory.
fn (mut x Kemono) setup_as(subcategory string) {
	mut category := x.cls.category
	if x.group(0) == 'coomer' {
		category = 'coomer'
		x.root = 'https://coomer.st'
		x.cookies_domain = '.coomer.st'
	}
	x.set_category(category, subcategory)
}

fn (mut x Kemono) init() ! {
	x.api = new_api(mut x)
	x.revisions = x.config('revisions')
	if x.revisions.truthy() {
		x.revisions_unique = x.revisions == v('unique')
	}
	order := x.config('order-revisions')
	x.revisions_reverse = order.truthy() && order.idx(0)!.str() in ['r', 'a']
}

// post_items is KemonoExtractor.items().
fn post_items(mut s PostSite) ! {
	mut x := s.kemono()
	generators := x.build_file_generators(x.config('files'))!
	announcements := x.config('announcements').truthy()
	archives := x.config('archives').truthy()
	archives_dict := x.archives_dict()
	comments := x.config('comments').truthy()
	dms := x.config('dms').truthy()
	max_posts := x.max_posts()!
	metadata := x.config('metadata', v(true)).truthy()
	original := x.config('original', v(false)).truthy()
	root_thmb := x.root_thumbnails()
	creator_info := new_dict()
	// the direct messages and announcements, which are requested once
	once := new_dict()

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

	// prevent files from being sent with gzip compression
	headers := dict({
		'Accept-Encoding': v('identity')
	})

	yield_post := fn [mut x, generators, announcements, archives, archives_dict, comments, dms, metadata, original, root_thmb, creator_info, once, duplicates, headers] (item Value) ! {
		post := if item.has('post') { item.at('post')! } else { item }
		service := post.at('service')!.str()
		creator_id := post.at('user')!.str()
		post_id := post.at('id')!.str()
		headers.set('Referer', '${x.root}/${service}/user/${creator_id}/post/${post_id}')
		post.set('_http_headers', headers)
		post.set('date',
			parse_datetime(post.get('published').or_(post.get('added')).or_(v('')))!)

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
		if dms {
			if !once.has('dms') {
				once.set('dms', x.api.creator_dms(service, creator_id)!)
			}
			post.set('dms', once.at('dms')!)
		}
		if announcements {
			if !once.has('announcements') {
				once.set('announcements', x.api.creator_announcements(service, creator_id)!)
			}
			post.set('announcements', once.at('announcements')!)
		}

		mut files := []Value{}
		mut hashes := map[string]bool{}
		post_archives := new_archives(archives_dict)
		post.set('archives', post_archives)

		for generator in generators {
			for file in files_of(generator, post)! {
				mut url := file.at('path')!.to_str()!

				if url.contains('\\') {
					url = url.replace('\\', '/')
					file.set('path', url)
				}

				mut hash := ''
				if m := find_hash.match_(url) {
					hash = m.group(1)
					file.set('hash', hash)
					type_ := file.at('type')!.str()
					if type_ !in duplicates && hash in hashes {
						x.log.debug('Skipping ${type_} ${url} (duplicate)')
						continue
					}
					hashes[hash] = true
				} else {
					file.set('hash', '')
				}

				url = x.data_url(url)!
				file.set('url', url)

				name := file.get('name')
				mut ext := ''
				if name.truthy() {
					text.nameext_from_name(name.str(), file)
					ext = text.ext_from_url(url)

					if !file.at('extension')!.truthy() {
						file.set('extension', ext)
					} else if ext == 'txt' && file.at('extension')! != v('txt') {
						file.set('_http_validate', value.func('_validate', fn (args []Value) !Value {
							return v(validate(args[0])!)
						}))
					}
				} else {
					text.nameext_from_url(url, file)
					ext = file.at('extension')!.str()
				}

				file.set('file_id', file.pop('id'))
				file.set('thumbnail', ext in util.exts_image)

				if ext in util.exts_archive
					|| (ext == 'bin' && file.at('extension')!.str() in util.exts_archive) {
					file.set('type', 'archive')
					add_archive(post_archives, hash, x.archive(post, file, hash, archives)!)
				}

				files << file
			}
		}

		post.set('count', files.len)
		post.set('original', original)
		x.yield_directory(post)!
		for i, file in files {
			post.set('num', i + 1)
			path := file.at('path')!.str()
			if original {
				post.update(file)
				x.yield_url(file.at('url')!.str(), post)!
			} else if file.at('thumbnail')!.truthy() {
				post.update(file)
				post.set('extension', 'jpg')
				x.yield_url(root_thmb + path, post)!
			} else {
				x.log.warning('${post_id}: Skipping ${value.slice(path, 7)}')
			}
		}
	}

	mut posts := i64(0)
	s.posts(fn [mut x, yield_post, max_posts, mut posts] (post Value) ! {
		if x.revisions.truthy() {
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

// root_thumbnails is the start of the URLs of thumbnails.
fn (x &Kemono) root_thumbnails() string {
	return x.root.replace('://', '://img.') + '/thumbnail/data'
}

// max_posts is the option 'max-posts', and 0 for all posts.
fn (x &Kemono) max_posts() !i64 {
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

// archives_dict tells whether the archives of a post are a dict, and not a list.
fn (x &Kemono) archives_dict() bool {
	return x.config('archives-format').str() in ['dict', 'object']
}

fn new_archives(is_dict bool) Value {
	return if is_dict { new_dict() } else { new_list() }
}

fn add_archive(archives Value, hash string, archive Value) {
	if archives.is_dict() {
		archives.set(hash, archive)
	} else {
		archives.push(archive)
	}
}

// archive has the metadata of an archive file.
fn (mut x Kemono) archive(post Value, file Value, hash string, request bool) !Value {
	if !request {
		return file.copy()
	}
	return x.request_archive(file, hash) or {
		x.log.warning("${post.at('id')!}: Failed to retrieve archive metadata of '${file.get('name')}' (${exception.name(err)}: ${err.msg()})")
		file.copy()
	}
}

fn (mut x Kemono) request_archive(file Value, hash string) !Value {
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

// data_url is the URL of a file from its path.
fn (x &Kemono) data_url(path string) !string {
	if path == '' {
		return value.new_error('IndexError', 'string index out of range')
	}
	if path[0] == `/` {
		return '${x.root}/data${path}'
	} else if path.starts_with(x.root) {
		return '${x.root}/data${value.slice(path, 20)}'
	}
	return path
}

fn (mut x Kemono) login() ! {
	username, password := x.get_auth_info()!
	if username != '' {
		key := value.tuple([v(username), v(x.cookies_domain)])
		x.cookies_update(x.cache('kemono._login_impl-${key}', fn [mut x, username, password] () !Value {
			return x.login_impl(username, password.str())!
		}, exp: 3650 * 86400, mem: false)!)
	}
}

fn (mut x Kemono) login_impl(username string, password string) !Value {
	x.log.info('Logging in as ${username}')

	url := x.root + '/api/v1/authentication/login'
	data := dict({
		'username': v(username)
		'password': v(password)
	})

	response := x.request(url, method: 'POST', json: data, fatal: .no)!
	if response.status >= 400 {
		return exception.authentication(login_error(response) or {
			'"Username or password is incorrect"'
		})
	}

	return extractor.cookie_dict(response.cookies)
}

fn login_error(response &http.Response) !string {
	return '"${response.json()!.at('error')!}"'
}

// Generator is what gets the files of a post.
enum Generator {
	file
	attachments
	inline
}

fn files_of(generator Generator, post Value) ![]Value {
	return match generator {
		.file { file_of(post)! }
		.attachments { attachments_of(post)! }
		.inline { inline_of(post) }
	}
}

fn file_of(post Value) ![]Value {
	file := post.at('file')!
	if !file.truthy() || !file.has('path') {
		return []
	}
	file.set('type', 'file')
	return [file]
}

fn attachments_of(post Value) ![]Value {
	attachments := post.at('attachments')!.iter()!
	for attachment in attachments {
		attachment.set('type', 'attachment')
	}
	return attachments
}

fn inline_of(post Value) []Value {
	return find_inline.findall(post.get('content').or_(v('')).str()).map(dict({
		'path': v(it)
		'name': v(it)
		'type': v('inline')
	}))
}

fn (x &Kemono) build_file_generators(filetypes Value) ![]Generator {
	if filetypes.is_none() {
		if x.category == 'coomer' {
			return [.file, .attachments, .inline]
		}
		return [.attachments, .file, .inline]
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

fn (mut x Kemono) revisions_get(post Value) !Value {
	props := post.get('props')
	if props.truthy() && props.has('revisions') {
		revs := new_list()
		for rev in props.at('revisions')!.iter()! {
			if rev.idx(1)!.has('revision_id') {
				revs.push(rev.idx(1)!)
			}
		}
		return revs
	}
	return x.api.creator_post_revisions(post.at('service')!.str(), post.at('user')!.str(),
		post.at('id')!.str())!
}

fn (mut x Kemono) revisions_post(item Value) ![]Value {
	revs := x.revisions_get(item)!

	post := if item.has('post') { item.at('post')! } else { item }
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

fn (mut x Kemono) revisions_all(post Value) ![]Value {
	revs := x.revisions_get(post)!.iter()!

	for rev in revs {
		rev.set('revision_hash', revision_hash(rev)!)
	}

	return x.number_revisions(revs)
}

// number_revisions sets the index and count of revisions, and gives them in the order of the options.
fn (x &Kemono) number_revisions(revs []Value) []Value {
	for i, rev in revs {
		rev.set('revision_index', revs.len - i)
		rev.set('revision_count', revs.len)
	}
	return if x.revisions_reverse { revs.reverse() } else { revs }
}

fn revision_hash(revision Value) !string {
	if revision.at('file')!.is_str() {
		revision.set('file', util.json_loads(revision.at('file')!.s)!)
		attachments := new_list()
		for a in revision.at('attachments')!.iter()! {
			attachments.push(util.json_loads(a.to_str()!)!)
		}
		revision.set('attachments', attachments)
	}

	rev := revision.copy()
	util.delete_items(rev, ['revision_id', 'added', 'next', 'prev'])
	rev.set('file', nameless(rev.at('file')!)!)
	attachments := new_list()
	for a in rev.at('attachments')!.iter()! {
		attachments.push(nameless(a)!)
	}
	rev.set('attachments', attachments)
	return util.sha1(value.json_dumps(rev, ensure_ascii: false, sort_keys: true))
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

// discord_server_info has a server, and a dict of its channels by their IDs.
fn (mut x Kemono) discord_server_info(server_id string) !(Value, Value) {
	info := x.cache('kemono._discord_server_info-${server_id}', fn [mut x, server_id] () !Value {
		server := x.api.discord_server(server_id)!
		channels := new_dict()
		for channel in server.at('channels')!.iter()! {
			channels.set_key(channel.at('id')!, channel)!
		}
		server.delete('channels')
		return value.tuple([server, channels])
	})!
	return info.idx(0)!, info.idx(1)!
}

// expand is `emit` for posts, or a function that gives it all of their data with a request for each of them.
fn (mut x Kemono) expand(emit Emit) Emit {
	if !x.config('expand').truthy() && x.config('endpoint').str() !in ['posts+', 'legacy+'] {
		return emit
	}
	return fn [mut x, emit] (post Value) ! {
		emit(x.api.creator_post(post.at('service')!.str(), post.at('user')!.str(), post.at('id')!.str())!)!
	}
}

fn validate(response Value) !bool {
	return response.at('headers', 'content-length')! != v('9')
		|| response.at('content')! != value.bytes('not found'.bytes())
}

// KemonoUser is for all posts from a kemono.cr user listing.
struct KemonoUser {
	Kemono
}

fn (mut x KemonoUser) setup() ! {
	x.setup_as(x.group(2))
}

fn (mut x KemonoUser) items() ! {
	post_items(mut x)!
}

fn (mut x KemonoUser) posts(emit Emit) ! {
	service, creator_id := x.group(2), x.group(3)
	params := text.parse_query(x.group(4))

	x.api.creator_posts(service, creator_id, params.get('o'), params.get('q'), params.get('tag'),
		x.expand(emit))!
}

// KemonoPosts is for kemono.cr post listings.
struct KemonoPosts {
	Kemono
}

fn (mut x KemonoPosts) items() ! {
	post_items(mut x)!
}

fn (mut x KemonoPosts) posts(emit Emit) ! {
	params := text.parse_query(x.group(4))
	x.api.posts(params.get('o'), params.get('q'), params.get('tag'), x.expand(emit))!
}

// KemonoPost is for a single kemono.cr post.
struct KemonoPost {
	Kemono
}

fn (mut x KemonoPost) setup() ! {
	x.setup_as(x.group(2))
}

fn (mut x KemonoPost) items() ! {
	post_items(mut x)!
}

fn (mut x KemonoPost) posts(emit Emit) ! {
	revision_id := x.group(6)
	post := x.api.creator_post(x.group(2), x.group(3), x.group(4))!
	if x.group(5) == '' {
		emit(post)!
		return
	}

	x.revisions = v(false)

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

// KemonoDiscord is for kemono.cr discord servers.
struct KemonoDiscord {
	Kemono
}

const find_discord_inline = re.re(r'https?://(?:cdn\.discordapp.com|media\.discordapp\.net)' +
	r"(/[A-Za-z0-9-._~:/?#\[\]@!$&'()*+,;%=]+)")

fn (mut x KemonoDiscord) items() ! {
	server_id, channel_id := x.group(2), x.group(3)

	server, channel := x.channel(server_id, channel_id) or {
		return exception.not_found('channel')
	}

	metadata := dict({
		'server':        server.at('name')!
		'server_id':     server.at('id')!
		'channel':       channel.at('name')!
		'channel_id':    channel.at('id')!
		'channel_nsfw':  channel.at('is_nsfw')!
		'channel_type':  channel.at('type')!
		'channel_topic': channel.at('topic')!
		'parent_id':     channel.at('parent_channel_id')!
	})

	archives := x.config('archives').truthy()
	archives_dict := x.archives_dict()
	original := x.config('original', v(false)).truthy()
	root_thmb := x.root_thumbnails()

	order := x.config('order-posts')
	post_count := if order.truthy() && order.idx(0)!.str() in ['r', 'd'] {
		channel.at('post_count')!
	} else {
		value.none_
	}
	max_posts := x.max_posts()!

	mut posts := i64(0)
	x.api.discord_channel(channel_id, post_count, fn [mut x, metadata, archives, archives_dict, original, root_thmb, max_posts, mut posts] (post Value) ! {
		mut files := []Value{}
		for attachment in post.at('attachments')!.iter()! {
			hash := if m := find_hash.match_(attachment.at('path')!.to_str()!) {
				m.group(1)
			} else {
				''
			}
			attachment.set('hash', hash)
			attachment.set('type', 'attachment')
			files << attachment
		}
		for path in find_discord_inline.findall(post.at('content')!.or_(v('')).str()) {
			files << dict({
				'path': v('https://cdn.discordapp.com' + path)
				'name': v(path)
				'type': v('inline')
				'hash': v('')
			})
		}

		post.update(metadata)
		post.set('date', parse_datetime(post.at('published')!)!)
		post.set('count', files.len)
		mut post_archives := value.tuple([])
		post.set('archives', post_archives)

		x.yield_directory(post)!

		for i, file in files {
			post.set('num', i + 1)
			hash := file.at('hash')!.str()
			post.set('hash', hash)
			post.set('type', file.at('type')!)
			url := file.at('path')!.str()

			name := file.get('name')
			mut ext := ''
			if name.truthy() {
				text.nameext_from_name(name.str(), post)
				ext = text.ext_from_url(url)
				if !post.at('extension')!.truthy() {
					post.set('extension', ext)
				}
			} else {
				text.nameext_from_url(url, post)
				ext = post.at('extension')!.str()
			}

			if ext in util.exts_archive {
				if !post_archives.truthy() {
					post_archives = new_archives(archives_dict)
					post.set('archives', post_archives)
				}
				post.set('type', 'archive')
				add_archive(post_archives, hash, x.archive(post, file, hash, archives)!)
			}

			if original {
				x.yield_url(x.data_url(url)!, post)!
			} else if ext in util.exts_image {
				post.set('extension', 'jpg')
				x.yield_url(root_thmb + url, post)!
			} else {
				x.log.warning('${post.at('id')!}: Skipping ${value.slice(url, 7)}')
			}
		}

		posts++
		if max_posts > 0 && posts >= max_posts {
			return value.stop_iteration()
		}
	}) or { value.stopped(err)! }
}

fn (mut x KemonoDiscord) channel(server_id string, channel_id string) !(Value, Value) {
	server, channels := x.discord_server_info(server_id)!
	return server, channels.at(channel_id)!
}

struct KemonoDiscordServer {
	Kemono
}

fn (mut x KemonoDiscordServer) items() ! {
	server_id := x.group(2)
	server, channels := x.discord_server_info(server_id)!
	for channel in channels.values() {
		url := '${x.root}/discord/server/${server_id}/${channel.at('id')!}#${channel.at('name')!}'
		x.yield_queue(url, dict({
			'server':     server
			'channel':    channel
			'_extractor': v('KemonoDiscordExtractor')
		}))!
	}
}

// KemonoFavorite is for kemono.cr favorites.
struct KemonoFavorite {
	Kemono
}

fn (mut x KemonoFavorite) items() ! {
	x.login()!

	params := text.parse_query(x.group(4))
	type_ := params.get('type').or_(x.config('favorites')).or_(v('artist')).str()

	sort := params.get('sort')
	order := params.get('order').or_(v('desc')).str()

	if type_ == 'artist' {
		users := x.api.account_favorites('artist')!
		x.queue_users(sorted(users, sort.or_(v('updated')).str(), order == 'desc')!)!
	} else if type_ == 'post' {
		posts := x.api.account_favorites('post')!
		for post in sorted(posts, sort.or_(v('faved_seq')).str(), order == 'desc')! {
			post.set('_extractor', 'KemonoPostExtractor')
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

fn (mut x Kemono) queue_users(users []Value) ! {
	for user in users {
		service := user.at('service')!.str()
		mut url := ''
		if service == 'discord' {
			user.set('_extractor', 'KemonoDiscordServerExtractor')
			url = '${x.root}/discord/server/${user.at('id')!}'
		} else {
			user.set('_extractor', 'KemonoUserExtractor')
			url = '${x.root}/${service}/user/${user.at('id')!}'
		}
		x.yield_queue(url, user)!
	}
}

// KemonoArtists is for kemono artists.
struct KemonoArtists {
	Kemono
}

fn (mut x KemonoArtists) items() ! {
	params := text.parse_query(x.group(2))
	mut users := x.api.creators()!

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

// KemonoAPI is an interface for the Kemono API v1.3.0
//
// https://kemono.cr/documentation/api
@[heap]
struct KemonoAPI {
	root    string
	headers Value
mut:
	extractor &Kemono
}

fn new_api(mut x Kemono) &KemonoAPI {
	return &KemonoAPI{
		extractor: x.kemono()
		root:      x.root + '/api'
		headers:   dict({
			'Accept': v('text/css')
		})
	}
}

fn (mut a KemonoAPI) posts(offset Value, query Value, tags Value, emit Emit) ! {
	endpoint := '/v1/posts'
	params := dict({
		'q':   query
		'o':   offset
		'tag': tags
	})
	a.pagination(endpoint, params, emit, key: 'posts')!
}

fn (mut a KemonoAPI) file(file_hash string) !Value {
	endpoint := '/v1/file/' + file_hash
	return a.call(endpoint)!
}

fn (mut a KemonoAPI) creators() !Value {
	endpoint := '/v1/creators'
	return a.call(endpoint)!
}

fn (mut a KemonoAPI) creator_posts(service string, creator_id string, offset Value, query Value, tags Value, emit Emit) ! {
	endpoint := '/v1/${service}/user/${creator_id}/posts'
	params := dict({
		'o':   offset
		'tag': tags
		'q':   query
	})
	a.pagination(endpoint, params, emit)!
}

fn (mut a KemonoAPI) creator_announcements(service string, creator_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/announcements'
	return a.call(endpoint)!
}

fn (mut a KemonoAPI) creator_dms(service string, creator_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/dms'
	return a.call(endpoint)!
}

fn (mut a KemonoAPI) creator_fancards(service string, creator_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/fancards'
	return a.call(endpoint)!
}

fn (mut a KemonoAPI) creator_post(service string, creator_id string, post_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/post/${post_id}'
	return a.call(endpoint)!
}

fn (mut a KemonoAPI) creator_post_comments(service string, creator_id string, post_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/post/${post_id}/comments'
	return a.call(endpoint, fatal: .no)!
}

fn (mut a KemonoAPI) creator_post_revisions(service string, creator_id string, post_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/post/${post_id}/revisions'
	return a.call(endpoint, fatal: .no)!
}

fn (mut a KemonoAPI) creator_profile(service string, creator_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/profile'
	return a.call(endpoint)!
}

fn (mut a KemonoAPI) creator_links(service string, creator_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/links'
	return a.call(endpoint)!
}

fn (mut a KemonoAPI) creator_tags(service string, creator_id string) !Value {
	endpoint := '/v1/${service}/user/${creator_id}/tags'
	return a.call(endpoint)!
}

fn (mut a KemonoAPI) discord_channel(channel_id string, post_count Value, emit Emit) ! {
	endpoint := '/v1/discord/channel/' + channel_id
	if post_count.is_none() {
		a.pagination(endpoint, new_dict(), emit, batch: 150)!
	} else {
		a.pagination_reverse(endpoint, new_dict(), 150, post_count.int(), emit)!
	}
}

fn (mut a KemonoAPI) discord_channel_lookup(server_id string) !Value {
	endpoint := '/v1/discord/channel/lookup/' + server_id
	return a.call(endpoint)!
}

fn (mut a KemonoAPI) discord_server(server_id string) !Value {
	endpoint := '/v1/discord/server/' + server_id
	return a.call(endpoint)!
}

fn (mut a KemonoAPI) account_favorites(type_ string) !Value {
	endpoint := '/v1/account/favorites'
	params := dict({
		'type': v(type_)
	})
	return a.call(endpoint, params: params)!
}

@[params]
struct CallArgs {
	params  Value
	headers Value
	fatal   extractor.Fatal
}

fn (mut a KemonoAPI) call(endpoint string, c CallArgs) !Value {
	headers := if c.headers.is_none() { a.headers } else { a.headers.merge(c.headers) }

	return a.extractor.request_json(a.root + endpoint,
		params:   c.params
		headers:  headers
		encoding: 'utf-8'
		fatal:    c.fatal
	)!
}

@[params]
struct PaginationArgs {
	batch i64 = 50
	key   string // of the posts; '' when they are the response itself
}

fn (mut a KemonoAPI) pagination(endpoint string, params Value, emit Emit, p PaginationArgs) ! {
	mut offset := text.parse_int(params.get('o'))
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

fn (mut a KemonoAPI) pagination_reverse(endpoint string, params Value, batch i64, count i64, emit Emit) ! {
	mut offset := count / batch * batch
	params.set('o', offset)

	for {
		data := a.call(endpoint, params: params)!

		if !data.truthy() {
			return
		}
		data.reverse()
		for post in data.iter()! {
			emit(post)!
		}

		if offset == 0 {
			return
		}
		offset -= batch
		params.set('o', offset)
	}
}
