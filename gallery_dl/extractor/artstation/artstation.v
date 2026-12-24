// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.artstation.com/
module artstation

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, RequestArgs, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, new_dict, new_list, v }

// site is what the classes have in common.
const site = Class{
	category:     'artstation'
	filename_fmt: '{category}_{id}_{asset[id]}_{title}.{extension}'
	root:         'https://www.artstation.com'
	tls12:        false
	browser:      'firefox'
}

pub const classes = [
	Class{
		...site
		name:          'ArtstationUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{userinfo[username]}']
		archive_fmt:   '{asset[id]}'
		pattern:       r'(?:https?://)?(?:(?:www\.)?artstation\.com/(?!artwork|projects|search)([^/?#]+)(?:/albums/all)?|((?!www)[\w-]+)\.artstation\.com(?:/projects)?)/?$'
		example:       'https://www.artstation.com/USER'
		new:           fn () Site {
			return &ArtstationUser{}
		}
	},
	Class{
		...site
		name:          'ArtstationAlbumExtractor'
		subcategory:   'album'
		directory_fmt: ['{category}', '{userinfo[username]}', 'Albums', '{album[id]} - {album[title]}']
		archive_fmt:   'a_{album[id]}_{asset[id]}'
		pattern:       r'(?:https?://)?(?:(?:www\.)?artstation\.com/(?!artwork|projects|search)([^/?#]+)|((?!www)[\w-]+)\.artstation\.com)/albums/(\d+)'
		example:       'https://www.artstation.com/USER/albums/12345'
		new:           fn () Site {
			return &ArtstationAlbum{}
		}
	},
	Class{
		...site
		name:          'ArtstationLikesExtractor'
		subcategory:   'likes'
		directory_fmt: ['{category}', '{userinfo[username]}', 'Likes']
		archive_fmt:   'f_{userinfo[id]}_{asset[id]}'
		pattern:       r'(?:https?://)?(?:www\.)?artstation\.com/(?!artwork|projects|search)([^/?#]+)/likes'
		example:       'https://www.artstation.com/USER/likes'
		new:           fn () Site {
			return &ArtstationLikes{}
		}
	},
	Class{
		...site
		name:          'ArtstationCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{user}', '{collection[id]} {collection[name]}']
		archive_fmt:   'c_{collection[id]}_{asset[id]}'
		pattern:       r'(?:https?://)?(?:www\.)?artstation\.com/(?!artwork|projects|search)([^/?#]+)/collections/(\d+)'
		example:       'https://www.artstation.com/USER/collections/12345'
		new:           fn () Site {
			return &ArtstationCollection{}
		}
	},
	Class{
		...site
		name:          'ArtstationCollectionsExtractor'
		subcategory:   'collections'
		directory_fmt: ['{category}', '{userinfo[username]}']
		archive_fmt:   '{asset[id]}'
		pattern:       r'(?:https?://)?(?:www\.)?artstation\.com/(?!artwork|projects|search)([^/?#]+)/collections/?$'
		example:       'https://www.artstation.com/USER/collections'
		new:           fn () Site {
			return &ArtstationCollections{}
		}
	},
	Class{
		...site
		name:          'ArtstationChallengeExtractor'
		subcategory:   'challenge'
		directory_fmt: ['{category}', 'Challenges', '{challenge[id]} - {challenge[title]}']
		filename_fmt:  '{submission_id}_{asset_id}_{filename}.{extension}'
		archive_fmt:   'c_{challenge[id]}_{asset_id}'
		pattern:       r'(?:https?://)?(?:www\.)?artstation\.com/c(?:hallenges|ontests)/[^/?#]+/c(?:ategori|halleng)es/(\d+)/?(?:\?sorting=([a-z]+))?'
		example:       'https://www.artstation.com/challenges/NAME/categories/12345'
		new:           fn () Site {
			return &ArtstationChallenge{}
		}
	},
	Class{
		...site
		name:          'ArtstationSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Searches', '{search[query]}']
		archive_fmt:   's_{search[query]}_{asset[id]}'
		pattern:       r'(?:https?://)?(?:\w+\.)?artstation\.com/search/?\?([^#]+)'
		example:       'https://www.artstation.com/search?query=QUERY'
		new:           fn () Site {
			return &ArtstationSearch{}
		}
	},
	Class{
		...site
		name:          'ArtstationArtworkExtractor'
		subcategory:   'artwork'
		directory_fmt: ['{category}', 'Artworks', '{artwork[sorting]!c}']
		archive_fmt:   'A_{asset[id]}'
		pattern:       r'(?:https?://)?(?:\w+\.)?artstation\.com/artwork/?\?([^#]+)'
		example:       'https://www.artstation.com/artwork?sorting=SORT'
		new:           fn () Site {
			return &ArtstationArtwork{}
		}
	},
	Class{
		...site
		name:          'ArtstationImageExtractor'
		subcategory:   'image'
		directory_fmt: ['{category}', '{userinfo[username]}']
		archive_fmt:   '{asset[id]}'
		pattern:       r'(?:https?://)?(?:(?:[\w-]+\.)?artstation\.com/(?:artwork|projects|search)|artstn\.co/p)/(\w+)'
		example:       'https://www.artstation.com/artwork/abcde'
		new:           fn () Site {
			return &ArtstationImage{}
		}
	},
	Class{
		...site
		name:          'ArtstationFollowingExtractor'
		subcategory:   'following'
		directory_fmt: ['{category}', '{userinfo[username]}']
		archive_fmt:   '{asset[id]}'
		pattern:       r'(?:https?://)?(?:www\.)?artstation\.com/(?!artwork|projects|search)([^/?#]+)/following'
		example:       'https://www.artstation.com/USER/following'
		new:           fn () Site {
			return &ArtstationFollowing{}
		}
	},
]

// Artstation is the base of the artstation extractors.
struct Artstation {
	extractor.Extractor
mut:
	user      string
	mviews    bool
	videos    bool
	external  bool
	previews  bool
	max_posts Value
}

// ProjectSite is a site whose items() is project_items().
interface ProjectSite {
	Site
mut:
	artstation() &Artstation
	// metadata returns general metadata.
	metadata() !Value
	// projects emits all relevant projects.
	projects(emit Emit) !
	// get_project_assets emits all assets associated with 'project_id'.
	get_project_assets(project_id string, emit Emit) !
}

fn (mut x Artstation) artstation() &Artstation {
	return unsafe { &x }
}

fn (mut x Artstation) setup() ! {
	x.user = if x.group(0) != '' { x.group(0) } else { x.group(1) }
}

fn (mut x Artstation) init() ! {
	x.session.headers.set('Cache-Control', 'max-age=0')
	x.mviews = x.config('mviews', v(true)).truthy()
	x.videos = x.config('videos', v(true)).truthy()
	x.external = x.config('external', v(false)).truthy()
	x.previews = x.config('previews', v(false)).truthy()
	x.max_posts = x.config('max-posts')
}

// project_items is ArtstationExtractor.items().
fn project_items(mut s ProjectSite) ! {
	mut x := s.artstation()
	data := s.metadata()!

	limited := x.max_posts.truthy()
	max_posts := x.max_posts.int()
	if limited && (!(x.max_posts.is_int() || x.max_posts.is_bool()) || max_posts < 0) {
		return value.new_error('ValueError',
			'Stop argument for islice() must be None or an integer: 0 <= x <= sys.maxsize.')
	}
	mut posts := i64(0)
	s.projects(fn [mut s, mut x, data, limited, max_posts, mut posts] (project Value) ! {
		mut num := 0
		s.get_project_assets(project.at('hash_id')!.str(), fn [mut x, data, mut num] (asset Value) ! {
			num++
			n := num
			asset.update(data)
			adict := asset.at('asset')!
			asset.set('num', n)
			x.yield_directory(asset)!

			if adict.at('has_embedded_player')!.truthy() {
				url := x.extract_embed(asset)!
				if url != '' {
					text.nameext_from_url(url, asset)
					x.yield_url(url, asset)!
				}
				if !x.previews {
					return
				}
			}

			if adict.at('has_image')!.truthy() {
				mut url := adict.at('image_url')!.to_str()!
				text.nameext_from_url(url, asset)

				url = no_cache(url)
				if url.contains('/images/images/') {
					lhs, _, rhs := text.partition(url, '/large/')
					if rhs != '' {
						url = '${lhs}/8k/${rhs}'
						asset.set('_fallback', image_fallback(lhs, rhs))
					}
				}

				x.yield_url(url, asset)!
			}
		})!

		posts++
		if limited && posts >= max_posts {
			return value.stop_iteration()
		}
	}) or { value.stopped(err)! }
}

// extract_embed is the URL of the file of an embedded player, or '' for none.
fn (mut x Artstation) extract_embed(asset Value) !string {
	adict := asset.at('asset')!
	player := adict.at('player_embedded')!.str()
	mut url := text.extr(player, 'src="', '"')
	if url == '' {
		url = text.extr(player, "src='", "'")
	}

	if url.starts_with(x.root) {
		// embed or video clip hosted on artstation
		kind := text.extr(adict.get_or('image_url', '').str(), '/assets/', '/')
		if kind == 'marmosets' {
			if !x.mviews {
				return ''
			}
			page := x.request(url)!.text()
			return text.extr(page, 'marmoset.embed(', '",').trim('"\' ')
		} else if kind != '' {
			if !x.videos {
				return ''
			}
			page := x.request(url)!.text()
			src, _ := text.extract(page, ' src="', '"', (page.index('id="video"') or { -1 }) + 1)
			return src
		}
	}

	if url != '' {
		// external URL
		if !x.external {
			return ''
		}
		asset.set('extension', 'mp4')
		return 'ytdl:' + url
	}

	x.log.debug(player)
	x.log.warning('Failed to extract embedded player URL (${adict.get('id')})')
	return ''
}

fn image_fallback(lhs string, rhs string) []string {
	return [
		'${lhs}/4k/${rhs}',
		'${lhs}/large/${rhs}',
		'${lhs}/medium/${rhs}',
		'${lhs}/small/${rhs}',
	]
}

fn (mut x Artstation) metadata() !Value {
	return value.dict({
		'userinfo': x.get_user_info(x.user)!
	})
}

fn (mut x Artstation) get_project_assets(project_id string, emit Emit) ! {
	url := '${x.root}/projects/${project_id}.json'

	data := x.request_json(url) or {
		if !exception.is_a(err, .http) {
			return err
		}
		x.log.warning(err.msg())
		return
	}

	title := data.at('title')!
	if !title.is_str() {
		return value.new_error('TypeError', "argument of type '${title.type_name()}' is not iterable")
	}
	data.set('title', text.unescape(title.s))
	description := data.at('description')!
	data.set('description', if description.is_str() {
		text.unescape(text.remove_html(description.s))
	} else {
		''
	})
	data.set('date', dt.parse_iso(data.at('created_at')!))

	assets := data.at('assets')!.iter()!
	data.delete('assets')

	data.set('count', assets.len)
	if assets.len == 1 {
		data.set('asset', assets[0])
		emit(data)!
	} else {
		for asset in assets {
			data.set('asset', asset)
			emit(data.copy())!
		}
	}
}

// get_user_info returns metadata for a specific user.
fn (mut x Artstation) get_user_info(username string) !Value {
	url := '${x.root}/users/${text.lower(username)}/quick.json'
	return x.request(url, notfound: 'user')!.json()!
}

// pagination emits the 'data' of all pages. With `json`, it sends that instead of the parameters.
fn (mut x Artstation) pagination(url string, params_ Value, json Value, emit Emit) ! {
	mut headers := {
		'Accept': 'application/json, text/plain, */*'
		'Origin': x.root
	}

	mut params := params_
	mut args := RequestArgs{}
	if json.truthy() {
		params = json
		headers['PUBLIC-CSRF-TOKEN'] = x.init_csrf_token()!
		args = RequestArgs{
			method:  'POST'
			headers: headers
			json:    json
		}
	} else {
		if !params.truthy() {
			params = new_dict()
		}
		args = RequestArgs{
			params:  params
			headers: headers
		}
	}

	mut total := 0
	mut page := 1

	for {
		params.set('page', page)
		data := x.request_json(url, args)!
		items := data.at('data')!.iter()!
		for item in items {
			emit(item)!
		}

		total += items.len
		if v(total).compare(data.at('total_count')!)! >= 0 {
			return
		}

		page++
	}
}

fn (mut x Artstation) init_csrf_token() !string {
	url := x.root + '/api/v2/csrf_protection/token.json'
	headers := {
		'Accept': '*/*'
		'Origin': x.root
	}
	return x.request_json(url, method: 'POST', headers: headers, json: new_dict())!.at('public_csrf_token')!.str()
}

// no_cache causes a cache miss to prevent Cloudflare 'optimizations'
//
// Cloudflare's 'Polish' optimization strips image metadata and may even
// recompress an image as lossy JPEG. This can be prevented by causing
// a cache miss when requesting an image by adding a random dummy query
// parameter.
//
// Ref:
// https://github.com/r888888888/danbooru/issues/3528
// https://danbooru.donmai.us/forum_topics/14952
fn no_cache(url string) string {
	sep := if url.contains('?') { '&' } else { '?' }
	token := util.generate_token(8)
	return url + sep + token[..4] + '=' + token[4..]
}

// ArtstationUser is for all projects of an artstation user.
struct ArtstationUser {
	Artstation
}

fn (mut x ArtstationUser) items() ! {
	project_items(mut x)!
}

fn (mut x ArtstationUser) projects(emit Emit) ! {
	url := '${x.root}/users/${x.user}/projects.json'
	params := value.dict({
		'album_id': v('all')
	})
	x.pagination(url, params, value.none_, emit)!
}

// ArtstationAlbum is for all projects in an artstation album.
struct ArtstationAlbum {
	Artstation
mut:
	album_id i64
}

fn (mut x ArtstationAlbum) setup() ! {
	x.Artstation.setup()!
	x.album_id = text.parse_int(x.group(2))
}

fn (mut x ArtstationAlbum) items() ! {
	project_items(mut x)!
}

fn (mut x ArtstationAlbum) metadata() !Value {
	userinfo := x.get_user_info(x.user)!

	for album in userinfo.at('albums_with_community_projects')!.iter()! {
		if album.at('id')! == v(x.album_id) {
			return value.dict({
				'userinfo': userinfo
				'album':    album
			})
		}
	}
	return exception.not_found('album')
}

fn (mut x ArtstationAlbum) projects(emit Emit) ! {
	url := '${x.root}/users/${x.user}/projects.json'
	params := value.dict({
		'album_id': v(x.album_id)
	})
	x.pagination(url, params, value.none_, emit)!
}

// ArtstationLikes is for liked projects of an artstation user.
struct ArtstationLikes {
	Artstation
}

fn (mut x ArtstationLikes) items() ! {
	project_items(mut x)!
}

fn (mut x ArtstationLikes) projects(emit Emit) ! {
	url := '${x.root}/users/${x.user}/likes.json'
	x.pagination(url, value.none_, value.none_, emit)!
}

// ArtstationCollection is for an artstation collection.
struct ArtstationCollection {
	Artstation
mut:
	collection_id string
}

fn (mut x ArtstationCollection) setup() ! {
	x.Artstation.setup()!
	x.collection_id = x.group(1)
}

fn (mut x ArtstationCollection) items() ! {
	project_items(mut x)!
}

fn (mut x ArtstationCollection) metadata() !Value {
	url := '${x.root}/collections/${x.collection_id}.json'
	params := value.dict({
		'username': v(x.user)
	})
	collection := x.request_json(url, params: params, notfound: x.cls.subcategory)!
	return value.dict({
		'collection': collection
		'user':       v(x.user)
	})
}

fn (mut x ArtstationCollection) projects(emit Emit) ! {
	url := '${x.root}/collections/${x.collection_id}/projects.json'
	params := value.dict({
		'collection_id': v(x.collection_id)
	})
	x.pagination(url, params, value.none_, emit)!
}

// ArtstationCollections is for an artstation user's collections.
struct ArtstationCollections {
	Artstation
}

fn (mut x ArtstationCollections) items() ! {
	params := value.dict({
		'username': v(x.user)
	})

	for collection in x.request_json(x.root + '/collections.json',
		params:   params
		notfound: x.cls.subcategory
	)!.iter()! {
		url := '${x.root}/${x.user}/collections/${collection.at('id')!}'
		collection.set('_extractor', 'ArtstationCollectionExtractor')
		x.yield_queue(url, collection)!
	}
}

// ArtstationChallenge is for submissions of artstation challenges.
struct ArtstationChallenge {
	Artstation
mut:
	challenge_id string
	sorting      string
}

fn (mut x ArtstationChallenge) setup() ! {
	x.Artstation.setup()!
	x.challenge_id = x.group(0)
	x.sorting = if x.group(1) != '' { x.group(1) } else { 'popular' }
}

fn (mut x ArtstationChallenge) items() ! {
	base := x.root + '/api/v2/competition/'
	challenge_url := '${base}challenges/${x.challenge_id}.json'
	submission_url := base + 'submissions.json'

	challenge := x.request_json(challenge_url)!
	x.yield_directory(value.dict({
		'challenge': challenge
	}))!

	submission_params := value.dict({
		'page':         v(1)
		'per_page':     v(50)
		'challenge_id': v(x.challenge_id)
		'sort_by':      v(x.sorting)
	})

	x.pagination(submission_url, submission_params, value.none_, fn [mut x, base, challenge] (submission Value) ! {
		update_url := '${base}submissions/${submission.at('id')!}/submission_updates.json'
		params := value.dict({
			'page':     v(1)
			'per_page': v(50)
		})
		x.pagination(update_url, params, value.none_, fn [mut x, challenge] (update Value) ! {
			update.set('challenge', challenge)
			for url in util.unique_sequence(text.extract_iter(update.at('body')!.str(), ' href="',
				'"')) {
				update.set('asset_id', id_from_url(url))
				text.nameext_from_url(url, update)
				x.yield_url(no_cache(url), update)!
			}
		})!
	})!
}

// id_from_url gets an image's submission ID from its URL.
fn id_from_url(url string) i64 {
	parts := url.split('/')
	return text.parse_int(parts#[7..10].join(''))
}

// ArtstationSearch is for artstation search results.
struct ArtstationSearch {
	Artstation
mut:
	params  Value
	query   string
	sorting string
	tags    []string
}

fn (mut x ArtstationSearch) setup() ! {
	x.Artstation.setup()!
	x.params = text.parse_query(x.group(0))
	query := x.params
	x.query = text.unquote(query.get('query').or_(query.get_or('q', '')).str())
	x.sorting = text.lower(query.get_or('sort_by', 'relevance').str())
	x.tags = query.get_or('tags', '').str().split(',')
}

fn (mut x ArtstationSearch) items() ! {
	project_items(mut x)!
}

fn (mut x ArtstationSearch) metadata() !Value {
	return value.dict({
		'search': value.dict({
			'query':   v(x.query)
			'sorting': v(x.sorting)
			'tags':    v(x.tags)
		})
	})
}

fn (mut x ArtstationSearch) projects(emit Emit) ! {
	filters := new_list()
	for key, val in x.params.items() {
		if key.ends_with('_ids') || key == 'tags' {
			filters.push(value.dict({
				'field':  v(key)
				'method': v('include')
				'value':  v(val.str().split(','))
			}))
		}
	}

	url := x.root + '/api/v2/search/projects.json'
	data := value.dict({
		'query':             v(x.query)
		'page':              value.none_
		'per_page':          v(50)
		'sorting':           v(x.sorting)
		'pro_first':         v(if x.config('pro-first', v(true)).truthy() { '1' } else { '0' })
		'filters':           filters
		'additional_fields': new_list()
	})
	x.pagination(url, value.none_, data, emit)!
}

// ArtstationArtwork is for projects on artstation's artwork page.
struct ArtstationArtwork {
	Artstation
mut:
	query Value
}

fn (mut x ArtstationArtwork) setup() ! {
	x.Artstation.setup()!
	x.query = text.parse_query(x.group(0))
}

fn (mut x ArtstationArtwork) items() ! {
	project_items(mut x)!
}

fn (mut x ArtstationArtwork) metadata() !Value {
	return value.dict({
		'artwork': x.query
	})
}

fn (mut x ArtstationArtwork) projects(emit Emit) ! {
	url := x.root + '/projects.json'
	x.pagination(url, x.query.copy(), value.none_, emit)!
}

// ArtstationImage is for images from a single artstation project.
struct ArtstationImage {
	Artstation
mut:
	project_id string
	assets     []Value
}

fn (mut x ArtstationImage) setup() ! {
	x.Artstation.setup()!
	x.project_id = x.group(0)
}

fn (mut x ArtstationImage) items() ! {
	project_items(mut x)!
}

fn (mut x ArtstationImage) metadata() !Value {
	x.assets = value.collect(fn [mut x] (emit Emit) ! {
		x.Artstation.get_project_assets(x.project_id, emit)!
	})!
	x.user = if x.assets.len > 0 {
		x.assets[0].at('user', 'username')!.as_str('lower')!
	} else {
		''
	}
	return x.Artstation.metadata()!
}

fn (mut x ArtstationImage) projects(emit Emit) ! {
	emit(value.dict({
		'hash_id': v(x.project_id)
	}))!
}

fn (mut x ArtstationImage) get_project_assets(project_id string, emit Emit) ! {
	for asset in x.assets {
		emit(asset)!
	}
}

// ArtstationFollowing is for a user's followed users.
struct ArtstationFollowing {
	Artstation
}

fn (mut x ArtstationFollowing) items() ! {
	x.pagination('${x.root}/users/${x.user}/following.json', value.none_, value.none_, fn [mut x] (user Value) ! {
		url := '${x.root}/${user.at('username')!}'
		user.set('_extractor', 'ArtstationUserExtractor')
		x.yield_queue(url, user)!
	})!
}
