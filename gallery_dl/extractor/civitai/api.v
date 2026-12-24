module civitai

import gallery_dl.dt
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, v }

// Api has the methods of the two APIs that the extractors call.
interface Api {
	headers Value
	nsfw    Value
mut:
	image(image_id string, emit Emit) !
	image_generationdata(image_id Value) !Value
	images(params Value, emit Emit) !
	// images_raw is images(params, defaults=False)
	images_raw(params Value, emit Emit) !
	images_gallery(model Value, version Value, user Value, emit Emit) !
	images_post(post_id Value) !Generator
	model(model_id string) !Value
	model_version(model_version_id Value) !Value
	models(params Value, emit Emit) !
	// models_raw is models(params, defaults=False)
	models_raw(params Value, emit Emit) !
	models_tag(tag string, emit Emit) !
	post(post_id Value) !Value
	posts(params Value, emit Emit) !
	// posts_raw is posts(params, defaults=False)
	posts_raw(params Value, emit Emit) !
	collection(collection_id Value) !Value
	collections(params Value, emit Emit) !
	tag_getvotabletags(image_id Value) !Value
	// user is `user(username)[0]`
	user(username string) !Value
	orchestrator_query_generated_images(emit Emit) !
	param_period() !Value
	param_sort() !Value
}

// CivitaiRestAPI is an interface for the Civitai Public REST API.
//
// https://developer.civitai.com/docs/api/public-rest
@[heap]
struct CivitaiRestAPI {
	root    string
	headers Value
	nsfw    Value
mut:
	extractor &Civitai
}

fn new_rest_api(mut x Civitai) !&CivitaiRestAPI {
	headers := v({
		'Content-Type': 'application/json'
	})
	add_api_key(mut x, headers)!

	nsfw := x.config('nsfw')
	return &CivitaiRestAPI{
		extractor: x.civitai()
		root:      x.root + '/api'
		headers:   headers
		nsfw:      if nsfw.is_none() || nsfw.same(v(true)) {
			v('X')
		} else if !nsfw.truthy() {
			v('Safe')
		} else {
			nsfw
		}
	}
}

fn add_api_key(mut x Civitai, headers Value) ! {
	api_key := x.config('api-key')
	if api_key.truthy() {
		x.log.debug('Using api_key authentication')
		headers.set('Authorization', 'Bearer ' + api_key.to_str()!)
	}
}

fn (mut a CivitaiRestAPI) image(image_id string, emit Emit) ! {
	a.images(v({
		'imageId': image_id
	}), emit)!
}

fn (mut a CivitaiRestAPI) images(params Value, emit Emit) ! {
	endpoint := '/v1/images'
	if !params.has('nsfw') {
		params.set('nsfw', a.nsfw)
	}
	a.pagination(endpoint, params, emit)!
}

fn (mut a CivitaiRestAPI) images_gallery(model Value, version Value, user Value, emit Emit) ! {
	a.images(dict({
		'modelId':        model.at('id')!
		'modelVersionId': version.at('id')!
	}), emit)!
}

fn (mut a CivitaiRestAPI) model(model_id string) !Value {
	endpoint := '/v1/models/' + model_id
	return a.call(endpoint, value.none_)!
}

fn (mut a CivitaiRestAPI) model_version(model_version_id Value) !Value {
	endpoint := '/v1/model-versions/' + model_version_id.str()
	return a.call(endpoint, value.none_)!
}

fn (mut a CivitaiRestAPI) models(params Value, emit Emit) ! {
	a.pagination('/v1/models', params, emit)!
}

fn (mut a CivitaiRestAPI) models_tag(tag string, emit Emit) ! {
	a.models(v({
		'tag': tag
	}), emit)!
}

// no_attribute is the error for what upstream's class does not have.
fn no_attribute(name string) IError {
	return value.new_error('AttributeError', "'CivitaiRestAPI' object has no attribute '${name}'")
}

fn (mut a CivitaiRestAPI) images_raw(params Value, emit Emit) ! {
	return value.new_error('TypeError', "CivitaiRestAPI.images() got an unexpected keyword argument 'defaults'")
}

fn (mut a CivitaiRestAPI) models_raw(params Value, emit Emit) ! {
	return value.new_error('TypeError', "CivitaiRestAPI.models() got an unexpected keyword argument 'defaults'")
}

fn (mut a CivitaiRestAPI) image_generationdata(image_id Value) !Value {
	return no_attribute('image_generationdata')
}

fn (mut a CivitaiRestAPI) images_post(post_id Value) !Generator {
	return no_attribute('images_post')
}

fn (mut a CivitaiRestAPI) post(post_id Value) !Value {
	return no_attribute('post')
}

fn (mut a CivitaiRestAPI) posts(params Value, emit Emit) ! {
	return no_attribute('posts')
}

fn (mut a CivitaiRestAPI) posts_raw(params Value, emit Emit) ! {
	return no_attribute('posts')
}

fn (mut a CivitaiRestAPI) collection(collection_id Value) !Value {
	return no_attribute('collection')
}

fn (mut a CivitaiRestAPI) collections(params Value, emit Emit) ! {
	return no_attribute('collections')
}

fn (mut a CivitaiRestAPI) tag_getvotabletags(image_id Value) !Value {
	return no_attribute('tag_getvotabletags')
}

fn (mut a CivitaiRestAPI) user(username string) !Value {
	return no_attribute('user')
}

fn (mut a CivitaiRestAPI) orchestrator_query_generated_images(emit Emit) ! {
	return no_attribute('orchestrator_queryGeneratedImages')
}

fn (mut a CivitaiRestAPI) param_period() !Value {
	return no_attribute('_param_period')
}

fn (mut a CivitaiRestAPI) param_sort() !Value {
	return no_attribute('_param_sort')
}

fn (mut a CivitaiRestAPI) call(endpoint string, params Value) !Value {
	url := if endpoint.starts_with('/') { a.root + endpoint } else { endpoint }

	response := a.extractor.request(url, params: params, headers: a.headers)!
	return response.json()!
}

fn (mut a CivitaiRestAPI) pagination(endpoint_ string, params_ Value, emit Emit) ! {
	mut endpoint := endpoint_
	mut params := params_
	for {
		data := a.call(endpoint, params)!
		for item in data.at('items')!.iter()! {
			emit(item)!
		}

		metadata := data.get('metadata')
		if !data.has('metadata') || (metadata.is_dict() && !metadata.has('nextPage')) {
			return
		}
		endpoint = metadata.at('nextPage')!.str()
		params = value.none_
	}
}

// CivitaiTrpcAPI is an interface for the Civitai tRPC API.
@[heap]
struct CivitaiTrpcAPI {
	root    string
	headers Value
	nsfw    Value
mut:
	extractor &Civitai = unsafe { nil }
}

fn new_trpc_api(mut x Civitai) !&CivitaiTrpcAPI {
	headers := v({
		'x-client':         'web'
		'x-client-date':    ''
		'x-client-version': '5.1.633'
	})
	add_api_key(mut x, headers)!

	nsfw := x.config('nsfw')
	return &CivitaiTrpcAPI{
		extractor: x.civitai()
		root:      x.root + '/api/trpc/'
		headers:   headers
		nsfw:      if nsfw.is_none() || nsfw.same(v(true)) {
			v(31)
		} else if !nsfw.truthy() {
			v(1)
		} else {
			nsfw
		}
	}
}

fn (mut a CivitaiTrpcAPI) image(image_id string, emit Emit) ! {
	endpoint := 'image.get'
	params := dict({
		'id': v(image_id).to_int()!
	})
	emit(a.call(endpoint, params, value.none_)!)!
}

fn (mut a CivitaiTrpcAPI) image_generationdata(image_id Value) !Value {
	endpoint := 'image.getGenerationData'
	params := dict({
		'id': image_id.to_int()!
	})
	return a.call(endpoint, params, value.none_)!
}

fn (mut a CivitaiTrpcAPI) images(params Value, emit Emit) ! {
	a.images_raw(merge_params(params, dict({
		'useIndex':      v(true)
		'period':        a.param_period()!
		'sort':          a.param_sort()!
		'withMeta':      v(false) // Metadata Only
		'fromPlatform':  v(false) // Made On-Site
		'browsingLevel': a.nsfw
		'include':       v(['cosmetics'])
	})), emit)!
}

fn (mut a CivitaiTrpcAPI) images_raw(params Value, emit Emit) ! {
	endpoint := 'image.getInfinite'
	a.pagination(endpoint, type_params(params)!, false, emit)!
}

fn (mut a CivitaiTrpcAPI) images_gallery(model Value, version Value, user Value, emit Emit) ! {
	endpoint := 'image.getImagesAsPostsInfinite'
	params := dict({
		'period':         a.param_period()!
		'sort':           a.param_sort()!
		'modelVersionId': version.at('id')!
		'modelId':        model.at('id')!
		'hidden':         v(false)
		'limit':          v(50)
		'browsingLevel':  a.nsfw
	})

	a.pagination(endpoint, params, false, fn [emit] (post Value) ! {
		for image in post.at('images')!.iter()! {
			emit(image)!
		}
	})!
}

fn (mut a CivitaiTrpcAPI) images_post(post_id Value) !Generator {
	params := dict({
		'postId':  post_id.to_int()!
		'pending': v(true)
	})
	return fn [mut a, params] (emit Emit) ! {
		a.images(params, emit)!
	}
}

fn (mut a CivitaiTrpcAPI) model(model_id string) !Value {
	endpoint := 'model.getById'
	params := dict({
		'id': v(model_id).to_int()!
	})
	return a.call(endpoint, params, value.none_)!
}

fn (mut a CivitaiTrpcAPI) model_version(model_version_id Value) !Value {
	endpoint := 'modelVersion.getById'
	params := dict({
		'id': model_version_id.to_int()!
	})
	return a.call(endpoint, params, value.none_)!
}

fn (mut a CivitaiTrpcAPI) models(params Value, emit Emit) ! {
	a.models_raw(merge_params(params, dict({
		'period':             a.param_period()!
		'periodMode':         v('published')
		'sort':               a.param_sort()!
		'pending':            v(false)
		'hidden':             v(false)
		'followed':           v(false)
		'earlyAccess':        v(false)
		'fromPlatform':       v(false)
		'supportsGeneration': v(false)
		'browsingLevel':      a.nsfw
	})), emit)!
}

fn (mut a CivitaiTrpcAPI) models_raw(params Value, emit Emit) ! {
	endpoint := 'model.getAll'
	a.pagination(endpoint, params, false, emit)!
}

fn (mut a CivitaiTrpcAPI) models_tag(tag string, emit Emit) ! {
	a.models(v({
		'tagname': tag
	}), emit)!
}

fn (mut a CivitaiTrpcAPI) post(post_id Value) !Value {
	endpoint := 'post.get'
	params := dict({
		'id': post_id.to_int()!
	})
	return a.call(endpoint, params, value.none_)!
}

fn (mut a CivitaiTrpcAPI) posts(params Value, emit Emit) ! {
	a.posts_raw(merge_params(params, dict({
		'browsingLevel': a.nsfw
		'period':        a.param_period()!
		'periodMode':    v('published')
		'sort':          a.param_sort()!
		'followed':      v(false)
		'draftOnly':     v(false)
		'pending':       v(true)
		'include':       v(['cosmetics'])
	})), emit)!
}

fn (mut a CivitaiTrpcAPI) posts_raw(params_ Value, emit Emit) ! {
	endpoint := 'post.getInfinite'
	params := type_params(params_)!
	a.pagination(endpoint, params, params.has('username'), emit)!
}

fn (mut a CivitaiTrpcAPI) collection(collection_id Value) !Value {
	endpoint := 'collection.getById'
	params := dict({
		'id': collection_id.to_int()!
	})
	return a.call(endpoint, params, value.none_)!.at('collection')!
}

fn (mut a CivitaiTrpcAPI) collections(params Value, emit Emit) ! {
	endpoint := 'collection.getInfinite'

	a.pagination(endpoint, type_params(merge_params(params, dict({
		'browsingLevel': a.nsfw
		'sort':          a.param_sort()!
	})))!, false, emit)!
}

fn (mut a CivitaiTrpcAPI) tag_getvotabletags(image_id Value) !Value {
	endpoint := 'tag.getVotableTags'
	params := dict({
		'id':   image_id.to_int()!
		'type': v('image')
	})
	return a.call(endpoint, params, value.none_)!
}

fn (mut a CivitaiTrpcAPI) user(username string) !Value {
	endpoint := 'user.getCreator'
	params := v({
		'username': username
	})
	return a.call(endpoint, params, value.none_)!
}

fn (mut a CivitaiTrpcAPI) orchestrator_query_generated_images(emit Emit) ! {
	endpoint := 'orchestrator.queryGeneratedImages'
	params := dict({
		'ascending': v(a.param_sort()! == v('Oldest'))
		'tags':      v(['gen'])
		'authed':    v(true)
	})
	a.pagination(endpoint, params, false, emit)!
}

fn (mut a CivitaiTrpcAPI) call(endpoint string, params Value, meta Value) !Value {
	url := a.root + endpoint

	input := dict({
		'json': params
	})
	if meta.truthy() {
		input.set('meta', dict({
			'values': meta
		}))
	}

	a.headers.set('x-client-date', i64(dt.time() * 1000).str())
	data := a.extractor.request_json(url,
		params:  v({
			'input': util.json_dumps(input)
		})
		headers: a.headers
	)!.at('result', 'data')!

	return if data.is_str() { unpack(util.json_loads(data.s)!)! } else { data.at('json')! }
}

// unpack is the value of a list whose dicts and lists have the indices of their values in it.
fn unpack(pack Value) !Value {
	return resolve(pack, pack.idx(0)!)!
}

fn resolve(pack Value, item Value) !Value {
	if item.is_dict() {
		if item.values().all(is_index(it)) {
			for key in item.keys() {
				item.set(key, resolve_index(pack, item.at(key)!)!)
			}
		}
	} else if item.is_list() && item.len() > 0 {
		if item.idx(0)! == v('Date') {
			return item.idx(1)!
		}
		if item.arr().all(is_index(it)) {
			for i in 0 .. int(item.len()) {
				item.set_idx(i, resolve_index(pack, item.idx(i)!)!)!
			}
		}
	}
	return item
}

fn is_index(x Value) bool {
	return x.is_int() && !x.is_bool()
}

// resolve_index is None for a negative index.
fn resolve_index(pack Value, index Value) !Value {
	i := index.int()
	if i < 0 {
		return value.none_
	}
	return resolve(pack, pack.idx(if i > max_int { max_int } else { int(i) })!)!
}

// pagination emits all items. With `user`, there are none if they are not of the user in `params`.
fn (mut a CivitaiTrpcAPI) pagination(endpoint string, params Value, user bool, emit Emit) ! {
	mut meta := value.none_

	cursor := a.extractor.init_cursor()
	if cursor.truthy() {
		params.set('cursor', cursor)
	} else if !params.has('cursor') {
		params.set('cursor', value.none_)
		meta = dict({
			'cursor': v(['undefined'])
		})
	}

	mut data := a.call(endpoint, params, meta)!
	if user && data.at('items')!.truthy()
		&& data.at('items')!.idx(0)!.at('user', 'username')! != params.at('username')! {
		return
	}

	for {
		for item in data.at('items')!.iter()! {
			emit(item)!
		}

		next := data.get('nextCursor')
		if !next.truthy() {
			return
		}

		params.set('cursor', a.extractor.update_cursor(next))
		data = a.call(endpoint, params, value.none_)!
	}
}

// merge_params combines the parameters of the user with the default ones.
fn merge_params(params_user Value, params_default Value) Value {
	params_default.update(params_user)
	return params_default
}

// type_params converts the values of parameters to the expected types.
fn type_params(params Value) !Value {
	for name in params.keys() {
		is_int := name in ['tags', 'tools', 'techniques', 'modelId', 'modelVersionId']
		if !is_int && name !in ['followed', 'newCreators', 'remixesOnly', 'nonRemixesOnly', 'withMeta',
			'fromPlatform', 'supportsGeneration'] {
			continue
		}
		val := params.at(name)!
		if val.is_str() {
			params.set(name, typed(val, is_int)!)
		} else if val.is_list() {
			mut list := []Value{}
			for item in val.arr() {
				list << typed(item, is_int)!
			}
			params.set(name, list)
		}
	}
	return params
}

fn typed(val Value, is_int bool) !Value {
	return if is_int { val.to_int()! } else { v(val == v('true')) }
}

fn (mut a CivitaiTrpcAPI) param_period() !Value {
	return a.extractor.config('period').or_(v('AllTime'))
}

fn (mut a CivitaiTrpcAPI) param_sort() !Value {
	sort := a.extractor.config('sort')
	if sort.truthy() {
		s := text.lower(sort.idx(0)!.as_str('lower')!)
		if 'drn'.contains(s) {
			return v('Newest')
		}
		if 'ao'.contains(s) {
			return v('Oldest')
		}
		return sort
	}
	return v('Newest')
}

struct CivitaiSearchAPI {
	root    string
	headers Value
mut:
	extractor &Civitai
}

fn new_search_api(mut x Civitai) !CivitaiSearchAPI {
	token := x.config('token')
	mut auth := 'Bearer 8c46eb2508e21db1e9828a97968d91ab1ca1caa5f70a00e88a2ba1e286603b61'
	if token.truthy() {
		auth = token.str()
		if !auth.contains(' ') {
			auth = 'Bearer ' + auth
		}
	}

	return CivitaiSearchAPI{
		extractor: x.civitai()
		root:      'https://search-new.civitai.com'
		headers:   v({
			'Authorization':        auth
			'Content-Type':         'application/json'
			'X-Meilisearch-Client': 'Meilisearch instant-meilisearch (v0.13.5) ; Meilisearch JavaScript (v0.34.0)'
			'Priority':             'u=4'
		})
	}
}

fn (mut a CivitaiSearchAPI) search(query Value, type_ Value, facets []string, nsfw Value, emit Emit) ! {
	endpoint := '/multi-search'

	a.pagination(endpoint, dict({
		'q':                     query
		'indexUid':              type_
		'facets':                v(facets)
		'attributesToHighlight': value.new_list()
		'highlightPreTag':       v('__ais-highlight__')
		'highlightPostTag':      v('__/ais-highlight__')
		'limit':                 v(51)
		'offset':                v(0)
		'filter':                v([generate_filter(nsfw)!])
	}), emit)!
}

fn (mut a CivitaiSearchAPI) search_models(query Value, type_ Value, nsfw Value, emit Emit) ! {
	facets := [
		'category.name',
		'checkpointType',
		'fileFormats',
		'lastVersionAtUnix',
		'tags.name',
		'type',
		'user.username',
		'version.baseModel',
	]
	a.search(query, type_.or_(v('models_v9')), facets, nsfw, emit)!
}

fn (mut a CivitaiSearchAPI) search_images(query Value, type_ Value, nsfw Value, emit Emit) ! {
	facets := [
		'aspectRatio',
		'baseModel',
		'createdAtUnix',
		'tagNames',
		'techniqueNames',
		'toolNames',
		'type',
		'user.username',
	]
	a.search(query, type_.or_(v('images_v6')), facets, nsfw, emit)!
}

fn (mut a CivitaiSearchAPI) call(endpoint string, query Value) !Value {
	url := a.root + endpoint
	params := util.json_dumps(dict({
		'queries': v([query])
	}))

	data := a.extractor.request_json(url, method: 'POST', headers: a.headers, data: v(params))!

	return data.at('results')!.idx(0)!
}

fn (mut a CivitaiSearchAPI) pagination(endpoint string, query Value, emit Emit) ! {
	limit := query.at('limit')!.int() - 1
	threshold := limit / 2

	for {
		data := a.call(endpoint, query)!

		items := data.at('hits')!
		for item in items.iter()! {
			emit(item)!
		}

		if items.len() < threshold {
			return
		}
		query.set('offset', query.at('offset')!.int() + limit)
	}
}

fn generate_filter(level Value) !string {
	if !level.is_int() {
		return value.new_error('TypeError', "unsupported operand type(s) for &: '${level.type_name()}' and 'int'")
	}
	mut fltr := []string{}
	for bit in [1, 2, 4, 8, 16] {
		if level.int() & bit != 0 {
			fltr << bit.str()
		}
	}

	if fltr.len == 0 {
		return '()'
	}
	return '(nsfwLevel=' + fltr.join(' OR nsfwLevel=') + ')'
}
