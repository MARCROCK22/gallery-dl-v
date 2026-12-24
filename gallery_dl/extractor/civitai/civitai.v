// Copyright 2024-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://civitai.com/ and https://civitai.red/
module civitai

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.unicodedata
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }

const base_pattern = r'(?:https?://)?civitai\.(?:red|com)'

// site is what the classes have in common.
const site = Class{
	browser:          'firefox'
	category:         'civitai'
	directory_fmt:    ['{category}', '{user[username]}', 'images']
	filename_fmt:     '{file[id]}.{extension}'
	archive_fmt:      '{file[uuid]}'
	root:             'https://civitai.red'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'CivitaiModelExtractor'
		subcategory:   'model'
		directory_fmt: ['{category}', '{user[username]}', '{model[id]}{model[name]:? //}',
			'{version[id]}{version[name]:? //}']
		pattern:       base_pattern + r'/models/(\d+)(?:/?\?modelVersionId=(\d+))?'
		example:       'https://civitai.red/models/12345/TITLE'
		new:           fn () Site {
			return &CivitaiModel{}
		}
	},
	Class{
		...site
		name:        'CivitaiImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/images/(\d+)'
		example:     'https://civitai.red/images/12345'
		new:         fn () Site {
			return &CivitaiImage{}
		}
	},
	Class{
		...site
		name:          'CivitaiCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{user_collection[username]}', 'collections',
			'{collection[id]}{collection[name]:? //}']
		pattern:       base_pattern + r'/collections/(\d+)'
		example:       'https://civitai.red/collections/12345'
		new:           fn () Site {
			return &CivitaiCollection{}
		}
	},
	Class{
		...site
		name:          'CivitaiPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{username|user[username]}', 'posts',
			'{post[id]}{post[title]:? //}']
		pattern:       base_pattern + r'/posts/(\d+)'
		example:       'https://civitai.red/posts/12345'
		new:           fn () Site {
			return &CivitaiPost{}
		}
	},
	Class{
		...site
		name:        'CivitaiTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '/tag/([^/?&#]+)'
		example:     'https://civitai.red/tag/TAG'
		new:         fn () Site {
			return &CivitaiTag{}
		}
	},
	Class{
		...site
		name:        'CivitaiSearchModelsExtractor'
		subcategory: 'search-models'
		pattern:     base_pattern + r'/search/models\?([^#]+)'
		example:     'https://civitai.red/search/models?query=QUERY'
		new:         fn () Site {
			return &CivitaiSearchModels{}
		}
	},
	Class{
		...site
		name:        'CivitaiSearchImagesExtractor'
		subcategory: 'search-images'
		pattern:     base_pattern + r'/search/images\?([^#]+)'
		example:     'https://civitai.red/search/images?query=QUERY'
		new:         fn () Site {
			return &CivitaiSearchImages{}
		}
	},
	Class{
		...site
		name:        'CivitaiModelsExtractor'
		subcategory: 'models'
		pattern:     base_pattern + r'/models(?:/?\?([^#]+))?(?:$|#)'
		example:     'https://civitai.red/models'
		new:         fn () Site {
			return &CivitaiModels{}
		}
	},
	Class{
		...site
		name:        'CivitaiImagesExtractor'
		subcategory: 'images'
		pattern:     base_pattern + r'/images(?:/?\?([^#]+))?(?:$|#)'
		example:     'https://civitai.red/images'
		new:         fn () Site {
			return &CivitaiImages{}
		}
	},
	Class{
		...site
		name:        'CivitaiVideosExtractor'
		subcategory: 'videos'
		pattern:     base_pattern + r'/videos(?:/?\?([^#]+))?(?:$|#)'
		example:     'https://civitai.red/videos'
		new:         fn () Site {
			return &CivitaiVideos{}
		}
	},
	Class{
		...site
		name:        'CivitaiPostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + r'/posts(?:/?\?([^#]+))?(?:$|#)'
		example:     'https://civitai.red/posts'
		new:         fn () Site {
			return &CivitaiPosts{}
		}
	},
	Class{
		...site
		name:        'CivitaiUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + r'/user/([^/?#]+)/?(?:$|\?|#)'
		example:     'https://civitai.red/user/USER'
		new:         fn () Site {
			return &CivitaiUser{}
		}
	},
	Class{
		...site
		name:        'CivitaiUserModelsExtractor'
		subcategory: 'user-models'
		pattern:     base_pattern + r'/user/([^/?#]+)/models/?(?:\?([^#]+))?'
		example:     'https://civitai.red/user/USER/models'
		new:         fn () Site {
			return &CivitaiUserModels{}
		}
	},
	Class{
		...site
		name:          'CivitaiUserPostsExtractor'
		subcategory:   'user-posts'
		directory_fmt: ['{category}', '{username|user[username]}', 'posts',
			'{post[id]}{post[title]:? //}']
		pattern:       base_pattern + r'/user/([^/?#]+)/posts/?(?:\?([^#]+))?'
		example:       'https://civitai.red/user/USER/posts'
		new:           fn () Site {
			return &CivitaiUserPosts{}
		}
	},
	Class{
		...site
		name:        'CivitaiUserImagesExtractor'
		subcategory: 'user-images'
		pattern:     base_pattern + r'/user/([^/?#]+)/images/?(?:\?([^#]+))?'
		example:     'https://civitai.red/user/USER/images'
		new:         fn () Site {
			return &CivitaiUserImages{}
		}
	},
	Class{
		...site
		name:          'CivitaiUserVideosExtractor'
		subcategory:   'user-videos'
		directory_fmt: ['{category}', '{username|user[username]}', 'videos']
		pattern:       base_pattern + r'/user/([^/?#]+)/videos/?(?:\?([^#]+))?'
		example:       'https://civitai.red/user/USER/videos'
		new:           fn () Site {
			return &CivitaiUserVideos{}
		}
	},
	Class{
		...site
		name:        'CivitaiUserCollectionsExtractor'
		subcategory: 'user-collections'
		pattern:     base_pattern + r'/user/([^/?#]+)/collections/?(?:\?([^#]+))?'
		example:     'https://civitai.red/user/USER/collections'
		new:         fn () Site {
			return &CivitaiUserCollections{}
		}
	},
	Class{
		...site
		name:          'CivitaiGeneratedExtractor'
		subcategory:   'generated'
		directory_fmt: ['{category}', 'generated']
		filename_fmt:  '{filename}.{extension}'
		pattern:       base_pattern + '/generate'
		example:       'https://civitai.red/generate'
		new:           fn () Site {
			return &CivitaiGenerated{}
		}
	},
]

// Generator emits the values of one of upstream's generators.
//
// V bug: https://github.com/vlang/v/issues/35888 (it needs `value.` here)
type Generator = fn (emit value.Emit) !

// generator_of goes through a list.
fn generator_of(list Value) Generator {
	return fn [list] (emit Emit) ! {
		for item in list.iter()! {
			emit(item)!
		}
	}
}

// Civitai is the base of the civitai extractors.
struct Civitai {
	extractor.Extractor
mut:
	api              Api = &CivitaiTrpcAPI{}
	params           Value
	reactions        bool // whether images() is upstream's _image_reactions()
	cursor           Value
	cursor_update    bool = true
	image_quality    string
	image_ext        string
	video_quality    string
	video_quality_fb string
	video_ext        string
	meta_generation  bool
	meta_version     bool
	meta_post        bool
	meta_tags        bool
}

// ModelSite is a site whose items() is model_items().
interface ModelSite {
	Site
mut:
	models(emit Emit) !
}

// PostSite is a site whose items() is post_items().
interface PostSite {
	Site
mut:
	posts(emit Emit) !
}

// ImageSite is a site whose items() is image_items().
interface ImageSite {
	Site
mut:
	images(emit Emit) !
}

fn (mut x Civitai) civitai() &Civitai {
	return unsafe { &x }
}

fn (mut x Civitai) init() ! {
	if x.config('api') == v('rest') {
		x.log.debug('Using REST API')
		x.api = new_rest_api(mut x)!
	} else {
		x.log.debug('Using tRPC API')
		x.api = new_trpc_api(mut x)!
	}

	option := x.config('quality')
	mut quality := ''
	if option.truthy() {
		quality = if option.is_str() { option.s } else { option.join(',') }
		x.image_quality = quality
		x.image_ext = if quality == 'original=true' { 'png' } else { 'jpg' }
	} else {
		x.image_quality = 'original=true'
		x.image_ext = 'png'
	}

	option_video := x.config('quality-videos')
	if option_video.truthy() {
		mut quality_video := if option_video.is_str() {
			option_video.s
		} else {
			option_video.join(',')
		}
		if v(quality_video).idx(0)! == v('+') {
			quality_video = x.image_quality + ',' + quality_video.trim_left('+,')
		}
		x.video_quality = quality_video
	} else if !option_video.is_none() && quality != '' {
		x.video_quality = x.image_quality
	} else {
		x.video_quality = 'original'
	}
	x.video_quality_fb = x.config('quality-fallback',
		v('transcode=true,original=true,quality=100')).str()
	x.video_ext = 'webm'

	metadata := x.config('metadata')
	if metadata.truthy() {
		names := if metadata.is_str() {
			metadata.s.split(',')
		} else if metadata.is_list() {
			metadata.strings()
		} else {
			['generation', 'version', 'post', 'tags']
		}
		x.meta_generation = 'generation' in names
		x.meta_version = 'version' in names
		x.meta_post = 'post' in names
		x.meta_tags = 'tags' in names
	}
}

// model_items is items() of the classes with models().
fn (mut x Civitai) model_items(mut s ModelSite) ! {
	data := v({
		'_extractor': 'CivitaiModelExtractor'
	})
	s.models(fn [mut x, data] (model Value) ! {
		url := '${x.root}/models/${model.at('id')!}'
		x.yield_queue(url, data)!
	})!
}

// post_items is items() of the classes with posts().
fn (mut x Civitai) post_items(mut s PostSite) ! {
	s.posts(fn [mut x] (item Value) ! {
		images := if item.has('images') {
			generator_of(item.at('images')!)
		} else {
			x.api.images_post(item.at('id')!)!
		}

		post := x.api.post(item.at('id')!)!
		post.set('date', dt.parse_iso(post.at('publishedAt')!))
		user := post.at('user')!
		post.delete('user')
		data := dict({
			'post': post
			'user': user
		})
		if x.meta_version {
			model, version := x.extract_meta_version(post, true)
			data.set('model', model)
			data.set('version', version)
		}

		x.yield_directory(data)!
		x.image_results(images, fn [mut x, data] (file Value) ! {
			file.update(data)
			x.yield_url(file.at('url')!.str(), file)!
		})!
	})!
}

// image_items is items() of the classes with images().
fn (mut x Civitai) image_items(mut s ImageSite) ! {
	s.images(fn [mut x] (file Value) ! {
		user := file.at('user')!
		file.delete('user')
		data := dict({
			'file': file
			'user': user
		})

		if x.meta_generation {
			data.set('generation', x.extract_meta_generation(file))
		}
		if x.meta_tags {
			data.set('tags', x.extract_meta_tags(file))
		}
		if x.meta_version {
			model, version := x.extract_meta_version(file, false)
			data.set('model', model)
			data.set('version', version)
			if file.has('post') {
				data.set('post', file.pop('post'))
			}
		}
		if x.meta_post && !data.has('post') {
			post := x.extract_meta_post(file)
			data.set('post', post)
			post.delete('user')
		}
		file.set('date', dt.parse_iso(file.at('createdAt')!))

		url := x.image_url(file)!
		data.set('url', url)
		text.nameext_from_url(url, data)
		x.default_extension(data, file)!
		if file.has('_fallback') {
			data.set('_fallback', file.pop('_fallback'))
		}
		x.yield_directory(data)!
		x.yield_url(url, data)!
	})!
}

fn (mut x Civitai) finalize(status int) ! {
	if status != 0 && x.cursor.truthy() {
		x.log.info("Use '-o cursor=${x.cursor}' to continue downloading from the current position")
	}
}

// default_extension sets the extension if the URL has none.
fn (x &Civitai) default_extension(data Value, file Value) ! {
	if !data.at('extension')!.truthy() {
		data.set('extension', if file.get('type') == v('video') { x.video_ext } else { x.image_ext })
	}
}

// image_url is upstream's _url().
fn (x &Civitai) image_url(image Value) !string {
	url := image.at('url')!.str()
	video := image.get('type') == v('video')
	quality := if video { x.video_quality } else { x.image_quality }

	if url.contains('/') {
		mut parts := text.rsplit(url, '/', 3)
		image.set('uuid', parts[1])
		if parts.len < 3 {
			return value.new_error('IndexError', 'list assignment index out of range')
		}
		parts[2] = quality
		return parts.join('/')
	}

	image.set('uuid', url)
	mut name := image.get('name').or_(v('')).str()
	if name == '' {
		mime := image.get('mimeType')
		ext := if mime.truthy() {
			_, _, subtype := text.rpartition(mime.str(), '/')
			subtype
		} else if video {
			x.video_ext
		} else {
			x.image_ext
		}
		name = '${image.get('id')}.${ext}'
	}

	base := 'https://image.civitai.com/xG1nkqKTMzGDvpLrqFT7WA/${url}/'
	if !video {
		return '${base}${quality}/${name}'
	}
	image.set('_fallback', value.tuple([v('${base}${x.video_quality_fb}/${name}')]))
	return 'https://image-b2.civitai.com/file/civitai-media-cache/${url}/${quality}'
}

fn (mut x Civitai) image_results(images Generator, emit Emit) ! {
	mut num := 0
	images(fn [mut x, emit, mut num] (file Value) ! {
		num++
		n := num
		data := text.nameext_from_url(file.at('url')!.str(), dict({
			'num':  v(n)
			'file': file
			'url':  v(x.image_url(file)!)
		}))
		x.default_extension(data, file)!
		if file.has('_fallback') {
			data.set('_fallback', file.pop('_fallback'))
		}
		filename := data.at('filename')!.str()
		if !file.has('id') && filename != '' && filename.runes().all(unicodedata.is_decimal(it)) {
			file.set('id', text.parse_int(filename))
		}
		if !file.has('date') && file.has('createdAt') {
			file.set('date', dt.parse_iso(file.at('createdAt')!))
		}
		if x.meta_generation {
			file.set('generation', x.extract_meta_generation(file))
		}
		if x.meta_tags {
			file.set('tags', x.extract_meta_tags(file))
		}
		emit(data)!
	})!
}

fn (mut x Civitai) image_reactions(emit Emit) ! {
	x.require_auth()!

	params := x.params
	params.set('authed', true)
	params.set('useIndex', false)
	if !params.has('reactions') {
		params.set('reactions', ['Like', 'Dislike', 'Heart', 'Laugh', 'Cry'])
	}
	x.api.images(params, emit)!
}

fn (mut x Civitai) init_cursor() Value {
	cursor := x.config('cursor', v(true))
	if !cursor.truthy() {
		x.cursor_update = false
	} else if cursor.is_str() {
		return cursor
	}
	return value.none_
}

fn (mut x Civitai) update_cursor(cursor Value) Value {
	if !x.cursor_update {
		return cursor
	}
	x.log.debug('Cursor: ${cursor}')
	x.cursor = cursor
	return cursor
}

fn (mut x Civitai) require_auth() ! {
	if !x.api.headers.has('Authorization')
		&& x.cookies.get_or('__Secure-civitai-token', '', '.civitai.red') == '' {
		// upstream wants to raise an AuthRequired error with 'api-key' and 'authenticated cookies',
		// but looks for it in `self.extractor.exc`
		return value.new_error('AttributeError', "'${x.name}' object has no attribute 'extractor'")
	}
}

fn parse_query(query string) Value {
	return text.parse_query_list(query, ['tags', 'reactions', 'baseModels', 'tools', 'techniques',
		'types', 'fileFormats'])
}

fn (mut x Civitai) extract_meta_generation(image Value) Value {
	return x.generation_of(image) or {
		x.log.traceback(err)
		value.none_
	}
}

fn (mut x Civitai) generation_of(image Value) !Value {
	return x.api.image_generationdata(image.at('id')!)!
}

fn (mut x Civitai) extract_meta_post(image Value) Value {
	return x.post_of(image) or {
		x.log.traceback(err)
		value.none_
	}
}

fn (mut x Civitai) post_of(image Value) !Value {
	post := x.api.post(image.at('postId')!)!
	post.set('date', dt.parse_iso(post.at('publishedAt')!))
	return post
}

fn (mut x Civitai) extract_meta_tags(image Value) Value {
	return x.tags_of(image) or {
		x.log.traceback(err)
		value.none_
	}
}

fn (mut x Civitai) tags_of(image Value) !Value {
	return x.api.tag_getvotabletags(image.at('id')!)!
}

// extract_meta_version returns the metadata of a model, and of its version.
fn (mut x Civitai) extract_meta_version(item Value, is_post bool) (Value, Value) {
	version := x.version_of(item, is_post) or {
		x.log.traceback(err)
		return value.none_, value.none_
	}
	return version.pop('model'), version
}

fn (mut x Civitai) version_of(item Value, is_post bool) !Value {
	version_id := x.extract_version_id(item, is_post)!
	if !version_id.truthy() {
		return value.none_
	}
	return x.model_version(version_id)!.copy()
}

// model_version is the cached model_version() of the API.
fn (mut x Civitai) model_version(version_id Value) !Value {
	return x.cache('civitai.model_version-${version_id}', fn [mut x, version_id] () !Value {
		return x.api.model_version(version_id)!
	})!
}

fn (mut x Civitai) extract_version_id(item Value, is_post bool) !Value {
	version_id := item.get('modelVersionId')
	if version_id.truthy() {
		return version_id
	}
	for key in ['modelVersionIds', 'modelVersionIdsManual'] {
		version_ids := item.get(key)
		if version_ids.truthy() {
			return version_ids.idx(0)!
		}
	}

	if is_post {
		return value.none_
	}

	post := x.api.post(item.at('postId')!)!
	item.set('post', post)
	post.delete('user')
	return x.extract_version_id(post, true)!
}

struct CivitaiModel {
	Civitai
}

fn (mut x CivitaiModel) items() ! {
	model := x.api.model(x.group(0))!

	key := if model.has('user') { 'user' } else { 'creator' }
	user := model.at(key)!
	model.delete(key)
	mut versions := model.at('modelVersions')!.iter()!
	model.delete('modelVersions')

	if x.has_group(1) {
		version_id := v(x.group(1)).to_int()!
		mut found := value.none_
		for version in versions {
			if version.at('id')! == version_id {
				found = version
				break
			}
		}
		if found.is_none() {
			found = x.model_version(version_id)!
		}
		versions = [found]
	}

	for version in versions {
		version.set('date', dt.parse_iso(version.at('createdAt')!))

		data := dict({
			'model':   model
			'version': version
			'user':    user
		})

		x.yield_directory(data)!
		x.extract_files(model, version, user, fn [mut x, data] (file Value) ! {
			file.update(data)
			x.yield_url(file.at('url')!.str(), file)!
		})!
	}
}

fn (mut x CivitaiModel) extract_files(model Value, version Value, user Value, emit Emit) ! {
	filetypes := x.config('files')
	if filetypes.is_none() {
		x.extract_files_image(version, user, emit)!
		return
	}

	names := if filetypes.is_str() { v(filetypes.s.split(',')) } else { filetypes }
	for name in names.iter()! {
		match name.as_str('rstrip')!.trim_right('s') {
			'model' { x.extract_files_model(model, version, emit)! }
			'image' { x.extract_files_image(version, user, emit)! }
			'gallery', 'gallerie' { x.extract_files_gallery(model, version, user, emit)! }
			else { return value.new_error('KeyError', value.str_repr(name.s.trim_right('s'))) }
		}
	}
}

fn (mut x CivitaiModel) extract_files_model(model Value, version Value, emit Emit) ! {
	mut files := []Value{}

	for i, file in version.at('files')!.iter()! {
		mut name, sep, mut ext := text.rpartition(file.at('name')!.as_str('rpartition')!, '.')
		if sep == '' {
			name = ext
			ext = 'bin'
		}
		file.set('uuid', 'model-${model.at('id')!}-${version.at('id')!}-${file.at('id')!}')
		files << dict({
			'num':            v(i + 1)
			'file':           file
			'filename':       v(name)
			'extension':      v(ext)
			'url':            file.get('downloadUrl').or_(v('${x.root}/api/download/models/${version.at('id')!}'))
			'_http_headers':  dict({
				'Authorization': x.api.headers.get('Authorization')
			})
			'_http_validate': value.func('_validate_file_model', fn [mut x] (args []Value) !Value {
				return v(x.validate_file_model(args[0])!)
			})
		})
	}

	for file in files {
		emit(file)!
	}
}

fn (mut x CivitaiModel) extract_files_image(version Value, user Value, emit Emit) ! {
	images := if version.has('images') {
		generator_of(version.at('images')!)
	} else {
		params := dict({
			'modelVersionId':     version.at('id')!
			'prioritizedUserIds': v([user.at('id')!])
			'period':             x.api.param_period()!
			'sort':               x.api.param_sort()!
			'limit':              v(20)
			'pending':            v(true)
		})
		x.images_without_defaults(params)
	}

	x.image_results(images, emit)!
}

// images_without_defaults is `self.api.images(params, defaults=False)`.
fn (mut x Civitai) images_without_defaults(params Value) Generator {
	return fn [mut x, params] (emit Emit) ! {
		x.api.images_raw(params, emit)!
	}
}

fn (mut x CivitaiModel) extract_files_gallery(model Value, version Value, user Value, emit Emit) ! {
	images := fn [mut x, model, version, user] (emit Emit) ! {
		x.api.images_gallery(model, version, user, emit)!
	}
	x.image_results(images, emit)!
}

fn (mut x CivitaiModel) validate_file_model(response Value) !bool {
	kind := response.at('headers')!.get('Content-Type').or_(v('')).str()
	if kind.starts_with('text/html') {
		alert := text.extr(response.at('text')!.str(), 'mantine-Alert-message">', '</div></div></div>')
		msg := if alert != '' {
			'"${text.remove_html(alert)}" - \'api-key\' required'
		} else {
			"'api-key' required to download this file"
		}
		x.log.warning(msg)
		return false
	}
	return true
}

struct CivitaiImage {
	Civitai
}

fn (mut x CivitaiImage) items() ! {
	x.image_items(mut x)!
}

fn (mut x CivitaiImage) images(emit Emit) ! {
	x.api.image(x.group(0), emit)!
}

struct CivitaiCollection {
	Civitai
}

fn (mut x CivitaiCollection) items() ! {
	cid := v(x.group(0)).to_int()!
	col := x.api.collection(cid)!
	x.kwdict.set('collection', col)
	x.kwdict.set('user_collection', col.pop('user'))

	x.params = dict({
		'collectionId':  cid
		'period':        x.api.param_period()!
		'sort':          x.api.param_sort()!
		'browsingLevel': x.api.nsfw
		'include':       v(['cosmetics'])
	})

	ctype := text.lower(col.get('type').or_(v('')).as_str('lower')!)
	match ctype {
		'image' { x.image_items(mut x)! }
		'post' { x.post_items(mut x)! }
		'model' { x.model_items(mut x)! }
		else { x.log.warning("Unsupported collection type '${ctype}'") }
	}
}

fn (mut x CivitaiCollection) images(emit Emit) ! {
	x.api.images_raw(x.params, emit)!
}

fn (mut x CivitaiCollection) posts(emit Emit) ! {
	x.api.posts_raw(x.params, emit)!
}

fn (mut x CivitaiCollection) models(emit Emit) ! {
	x.api.models_raw(x.params, emit)!
}

struct CivitaiPost {
	Civitai
}

fn (mut x CivitaiPost) items() ! {
	x.post_items(mut x)!
}

fn (mut x CivitaiPost) posts(emit Emit) ! {
	emit(dict({
		'id': v(x.group(0)).to_int()!
	}))!
}

struct CivitaiTag {
	Civitai
}

fn (mut x CivitaiTag) items() ! {
	x.model_items(mut x)!
}

fn (mut x CivitaiTag) models(emit Emit) ! {
	tag := text.unquote(x.group(0))
	x.api.models_tag(tag, emit)!
}

struct CivitaiSearchModels {
	Civitai
}

fn (mut x CivitaiSearchModels) items() ! {
	x.model_items(mut x)!
}

fn (mut x CivitaiSearchModels) models(emit Emit) ! {
	params := parse_query(x.group(0))
	mut api := new_search_api(mut x.Civitai)!
	api.search_models(params.get('query'), params.get('sortBy'), x.api.nsfw, emit)!
}

struct CivitaiSearchImages {
	Civitai
}

fn (mut x CivitaiSearchImages) items() ! {
	x.image_items(mut x)!
}

fn (mut x CivitaiSearchImages) images(emit Emit) ! {
	params := parse_query(x.group(0))
	mut api := new_search_api(mut x.Civitai)!
	api.search_images(params.get('query'), params.get('sortBy'), x.api.nsfw, emit)!
}

struct CivitaiModels {
	Civitai
}

fn (mut x CivitaiModels) items() ! {
	x.model_items(mut x)!
}

fn (mut x CivitaiModels) models(emit Emit) ! {
	params := parse_query(x.group(0))
	x.api.models(params, emit)!
}

struct CivitaiImages {
	Civitai
}

fn (mut x CivitaiImages) items() ! {
	x.image_items(mut x)!
}

fn (mut x CivitaiImages) images(emit Emit) ! {
	params := parse_query(x.group(0))
	params.set('types', ['image'])
	x.api.images(params, emit)!
}

struct CivitaiVideos {
	Civitai
}

fn (mut x CivitaiVideos) items() ! {
	x.image_items(mut x)!
}

fn (mut x CivitaiVideos) images(emit Emit) ! {
	params := parse_query(x.group(0))
	params.set('types', ['video'])
	x.api.images(params, emit)!
}

struct CivitaiPosts {
	Civitai
}

fn (mut x CivitaiPosts) items() ! {
	x.post_items(mut x)!
}

fn (mut x CivitaiPosts) posts(emit Emit) ! {
	params := parse_query(x.group(0))
	x.api.posts(params, emit)!
}

struct CivitaiUser {
	Civitai
}

fn (mut x CivitaiUser) items() ! {
	base := '${x.root}/user/${x.group(0)}/'
	x.dispatch_extractors([
		['CivitaiUserModelsExtractor', base + 'models'],
		['CivitaiUserPostsExtractor', base + 'posts'],
		['CivitaiUserImagesExtractor', base + 'images'],
		['CivitaiUserVideosExtractor', base + 'videos'],
		['CivitaiUserCollectionsExtractor', base + 'collections'],
	], default: ['user-images', 'user-videos'])!
}

struct CivitaiUserModels {
	Civitai
}

fn (mut x CivitaiUserModels) items() ! {
	x.model_items(mut x)!
}

fn (mut x CivitaiUserModels) models(emit Emit) ! {
	params := parse_query(x.group(1))
	params.set('username', text.unquote(x.group(0)))
	x.api.models(params, emit)!
}

struct CivitaiUserPosts {
	Civitai
}

fn (mut x CivitaiUserPosts) items() ! {
	x.post_items(mut x)!
}

fn (mut x CivitaiUserPosts) posts(emit Emit) ! {
	params := parse_query(x.group(1))
	params.set('username', text.unquote(x.group(0)))
	x.api.posts(params, emit)!
}

struct CivitaiUserImages {
	Civitai
}

fn (mut x CivitaiUserImages) setup() ! {
	x.setup_files('image')
}

// setup_files is __init__() for the images or the videos of a user.
fn (mut x Civitai) setup_files(kind string) {
	x.params = parse_query(x.group(1))
	x.params.set('types', [kind])
	if x.params.get('section') == v('reactions') {
		x.set_category(x.cls.category, 'reactions-${kind}s')
		x.reactions = true
	} else {
		x.params.set('username', text.unquote(x.group(0)))
	}
}

fn (mut x CivitaiUserImages) items() ! {
	x.image_items(mut x)!
}

fn (mut x CivitaiUserImages) images(emit Emit) ! {
	x.user_images(emit)!
}

// user_images is images() for the images or the videos of a user.
fn (mut x Civitai) user_images(emit Emit) ! {
	if x.reactions {
		x.image_reactions(emit)!
	} else {
		x.api.images(x.params, emit)!
	}
}

struct CivitaiUserVideos {
	Civitai
}

fn (mut x CivitaiUserVideos) setup() ! {
	x.setup_files('video')
}

fn (mut x CivitaiUserVideos) items() ! {
	x.image_items(mut x)!
}

fn (mut x CivitaiUserVideos) images(emit Emit) ! {
	x.user_images(emit)!
}

struct CivitaiUserCollections {
	Civitai
}

fn (mut x CivitaiUserCollections) items() ! {
	params := parse_query(x.group(1))
	params.set('userId', x.api.user(text.unquote(x.group(0)))!.at('id')!)

	base := x.root + '/collections/'
	x.api.collections(params, fn [mut x, base] (collection Value) ! {
		collection.set('_extractor', 'CivitaiCollectionExtractor')
		x.yield_queue(base + collection.at('id')!.str(), collection)!
	})!
}

// CivitaiGenerated is for your generated files feed.
struct CivitaiGenerated {
	Civitai
}

fn (mut x CivitaiGenerated) items() ! {
	x.require_auth()!

	x.api.orchestrator_query_generated_images(fn [mut x] (gen Value) ! {
		gen.set('date', dt.parse_iso(gen.at('createdAt')!))
		x.yield_directory(gen)!
		steps := if gen.has('steps') { gen.pop('steps') } else { new_list() }
		for step in steps.iter()! {
			images := if step.has('images') { step.pop('images') } else { new_list() }
			for image in images.iter()! {
				data := dict({
					'file': image
				}).merge(step).merge(gen)
				url := image.at('url')!.str()
				x.yield_url(url, text.nameext_from_url(url, data))!
			}
		}
	})!
}
