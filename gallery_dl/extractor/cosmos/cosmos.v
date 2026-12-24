// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.cosmos.so/
module cosmos

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?cosmos\.so'

// site is what the classes have in common.
const site = Class{
	category:     'cosmos'
	filename_fmt: '{id}{num:?_//}_{filename}.{extension}'
	archive_fmt:  '{id}_{filename}'
	root:         'https://www.cosmos.so'
}

pub const classes = [
	Class{
		...site
		name:        'CosmosElementExtractor'
		subcategory: 'element'
		pattern:     base_pattern + r'/e/(\d+)'
		example:     'https://cosmos.so/e/1234567890'
		new:         fn () Site {
			return &CosmosElement{}
		}
	},
	Class{
		...site
		name:          'CosmosSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'Search', '{search_tags}']
		pattern:       base_pattern + '/search/elements/([^/?#]+)'
		example:       'https://www.cosmos.so/search/elements/QUERY'
		new:           fn () Site {
			return &CosmosSearch{}
		}
	},
	Class{
		...site
		name:        'CosmosCollectionsExtractor'
		subcategory: 'collections'
		pattern:     base_pattern + r'/([^/?#]+)/collections(?:$|\?|#)'
		example:     'https://cosmos.so/USER/collections'
		new:         fn () Site {
			return &CosmosCollections{}
		}
	},
	Class{
		...site
		name:          'CosmosCollectionExtractor'
		subcategory:   'collection'
		directory_fmt: ['{category}', '{user[username]} ({user[id]})',
			'{collection[name]} ({collection[id]})']
		pattern:       base_pattern + '/([^/?#]+)/([^/?#]+)'
		example:       'https://cosmos.so/USER/COLLECTION'
		new:           fn () Site {
			return &CosmosCollection{}
		}
	},
	Class{
		...site
		name:          'CosmosUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user[username]} ({user[id]})']
		pattern:       base_pattern + '/([^/?#]+)'
		example:       'https://cosmos.so/USER'
		new:           fn () Site {
			return &CosmosUser{}
		}
	},
]

const root_graphql = 'https://api.cosmos.so/graphql'

// Cosmos is the base of the cosmos extractors.
struct Cosmos {
	extractor.Extractor
mut:
	fmt Value
}

// ElementsSite is a site whose items() is element_items().
interface ElementsSite {
	Site
mut:
	cosmos() &Cosmos
	elements(emit Emit) !
}

fn (mut x Cosmos) cosmos() &Cosmos {
	return unsafe { &x }
}

fn (mut x Cosmos) init() ! {
	x.fmt = x.config('format', v('jpeg'))
}

fn (mut x Cosmos) request_graphql(opname string, variables Value) !Value {
	headers := {
		'Accept':        'application/graphql-response+json,application/json;q=0.9'
		'content-type':  'application/json'
		'x-client-name': 'cosmos-web'
	}
	data := dict({
		'operationName': v(opname)
		'variables':     variables
		'extensions':    dict({
			'clientLibrary': v({
				'name':    '@apollo/client'
				'version': '4.1.4'
			})
		})
		'query':         v(graphql[opname])
	})
	res := x.request_json('${root_graphql}?q=${opname}',
		method:  'POST'
		headers: headers
		json:    data
	)!.at('data')!
	if !res.is_dict() {
		return value.new_error('AttributeError',
			"'${res.type_name()}' object has no attribute 'popitem'")
	}
	values := res.values()
	if values.len == 0 {
		return value.new_error('KeyError', "'popitem(): dictionary is empty'")
	}
	return values.last()
}

// element_items is CosmosExtractor.items().
fn element_items(mut s ElementsSite) ! {
	mut x := s.cosmos()
	s.elements(fn [mut x] (element Value) ! {
		element.set('date', dt.parse_iso(element.get('createdAt')))

		caption := element.pop('generatedCaption')
		element.set('description', if caption.truthy() {
			caption.get_or('text', '')
		} else {
			v('')
		})

		files := x.extract_files(element)!
		element.set('count', files.len)

		x.yield_directory(element)!
		for file in files {
			file.update(element)
			x.yield_url(file.at('url')!.str(), file)!
		}
	})!
}

fn (mut x Cosmos) extract_files(ele Value) ![]Value {
	media := ele.at('media') or {
		x.log.traceback(err)
		return []
	}
	ele.delete('media')

	medias := ele.pop('multipleMedia')
	if medias.truthy() {
		mut files := []Value{}
		for num, med in medias.iter()! {
			med.set('num', num + 1)
			files << x.extract_media(med)!
		}
		return files
	}

	return [x.extract_media(media)!]
}

fn (x &Cosmos) extract_media(media Value) !Value {
	url := media.at('url')!.as_str('rstrip')!.trim_right('.')
	name := url.all_after_last('/')
	if media.has('mux') {
		mux := media.at('mux')!
		if mux.truthy() {
			media.set('url', 'ytdl:' + mux.at('playbackUrl')!.to_str()!)
			media.set('_fallback', [mux.get('downloadableUrl').or_(mux.get('mp4Url'))])
		} else {
			media.set('url', 'ytdl:' + url)
		}
		media.set('_ytdl_manifest', 'hls')
		media.set('filename', value.slice(name, 0, -4))
		media.set('extension', 'mp4')
	} else {
		media.set('filename', name)
		if x.fmt.is_none() {
			media.set('extension', 'avif')
		} else {
			media.set('url', '${url}?format=${x.fmt}')
			media.set('extension', x.fmt)
		}
	}

	return media
}

fn (mut x Cosmos) extract_user(username string) !Value {
	return x.user_data(username) or { return exception.not_found('user') }
}

// user_data is what upstream has in the `try` of _extract_user().
fn (mut x Cosmos) user_data(username string) !Value {
	page := x.request('${x.root}/${username}')!.text()
	data := text.iextr(page, ',"username":"', '"data":{"user":{', '},"networkStatus"')
	return util.json_loads('{"user":{' + data + '}')!.at('user')!
}

@[params]
struct PaginationArgs {
	unpack bool
}

fn (mut x Cosmos) pagination(opname string, variables Value, emit Emit, a PaginationArgs) ! {
	for {
		data := x.request_graphql(opname, variables)!

		for item in data.at('items')!.iter()! {
			if a.unpack {
				emit(item.at('element')!)!
			} else {
				emit(item)!
			}
		}

		meta := data.at('meta') or { value.none_ }
		if !meta.is_dict() {
			// upstream means to log the error, but calls a method that does not exist
			return value.new_error('AttributeError',
				"'${x.name}' object has no attribute 'traceback'")
		}
		cursor := meta.get('nextPageCursor')
		variables.set('pageCursor', cursor)
		if !cursor.truthy() {
			break
		}
	}
}

struct CosmosElement {
	Cosmos
}

fn (mut x CosmosElement) items() ! {
	element_items(mut x)!
}

fn (mut x CosmosElement) elements(emit Emit) ! {
	emit(x.request_graphql('GetElementDetails', dict({
		'elementId':  v(x.group(0)).to_int()!
		'userId':     v(0)
		'isLoggedIn': v(false)
	}))!.at('element')!)!
}

struct CosmosSearch {
	Cosmos
}

fn (mut x CosmosSearch) items() ! {
	element_items(mut x)!
}

fn (mut x CosmosSearch) elements(emit Emit) ! {
	tag := text.unquote(x.group(0))
	x.kwdict.set('search_tags', tag)
	x.pagination('SearchGlobalElements', dict({
		'searchTerm':  v(tag)
		'origin':      v('SEARCH_BOX')
		'contentType': value.none_
		'order':       value.none_
		'color':       value.none_
	}), emit)!
}

struct CosmosCollections {
	Cosmos
}

fn (mut x CosmosCollections) items() ! {
	user := x.extract_user(x.group(0))!
	x.kwdict.set('user', user)
	variables := dict({
		'pageSize':   v(20)
		'ownerId':    user.at('id')!
		'userId':     v(0)
		'isLoggedIn': v(false)
		'order':      v('PUBLIC')
		'filters':    dict({
			'isPrivate': v(false)
		})
	})

	base := '${x.root}/${user.at('username')!}/'
	x.pagination('GetUserClusters', variables, fn [mut x, base] (collection Value) ! {
		collection.set('_extractor', 'CosmosCollectionExtractor')
		x.yield_queue(base + collection.at('slug')!.to_str()!, collection)!
	})!
}

struct CosmosCollection {
	Cosmos
}

fn (mut x CosmosCollection) items() ! {
	element_items(mut x)!
}

fn (mut x CosmosCollection) elements(emit Emit) ! {
	username, collection := x.group(0), x.group(1)
	mut variables := dict({
		'slug':            v(text.unquote(collection))
		'ownerUsername':   v(text.unquote(username))
		'userId':          v(0)
		'fetchSubCluster': v(false)
		'isLoggedIn':      v(false)
	})
	cluster := x.request_graphql('GetClusterBasic', variables)!
	x.kwdict.set('collection', cluster)
	if !cluster.is_dict() {
		return value.new_error('AttributeError',
			"'${cluster.type_name()}' object has no attribute 'pop'")
	}
	x.kwdict.set('user', cluster.pop('owner'))

	variables = dict({
		'clusterId':        cluster.at('id')!
		'userId':           v(0)
		'isLoggedIn':       v(false)
		'showCollaborator': v(false)
	})
	x.pagination('GetClusterElements', variables, emit, unpack: true)!
}

struct CosmosUser {
	Cosmos
}

fn (mut x CosmosUser) items() ! {
	element_items(mut x)!
}

fn (mut x CosmosUser) elements(emit Emit) ! {
	username := x.group(0)
	mut uid := value.none_
	if username.starts_with('id:') {
		uid = v(username[3..]).to_int()!
	} else {
		user := x.extract_user(username)!
		x.kwdict.set('user', user)
		uid = user.at('id')!
	}

	variables := dict({
		'userId':        uid
		'callingUserId': v(0)
		'isLoggedIn':    v(false)
	})
	x.pagination('GetUserPublicElementsV2', variables, emit)!
}
