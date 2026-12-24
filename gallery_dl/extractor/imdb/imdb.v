// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.imdb.com/
module imdb

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?imdb\.com'

// site is what the classes have in common.
const site = Class{
	category: 'imdb'
	root:     'https://www.imdb.com'
}

pub const classes = [
	Class{
		...site
		name:          'ImdbNameImagesExtractor'
		subcategory:   'name-images'
		directory_fmt: ['{category}', '{name}', 'Photos']
		filename_fmt:  '{num:>03}{titles:J - /? //} ({id}).{extension}'
		archive_fmt:   '{name}.{id}'
		pattern:       base_pattern + r'/name/(nm\d+)/mediaviewer'
		example:       'https://www.imdb.com/name/nm012345/mediaviewer/'
		new:           fn () Site {
			return &ImdbNameImages{}
		}
	},
	Class{
		...site
		name:          'ImdbTitleImagesExtractor'
		subcategory:   'title-images'
		directory_fmt: ['{category}', '{title}', 'Photos']
		filename_fmt:  '{num:>03}{names:J - /? //} ({id}).{extension}'
		archive_fmt:   '{title}.{id}'
		pattern:       base_pattern + r'/title/(tt\d+)/mediaviewer'
		example:       'https://www.imdb.com/title/tt012345/mediaviewer/'
		new:           fn () Site {
			return &ImdbTitleImages{}
		}
	},
]

const gql_hashes = {
	'NameImages':  '4223ddf53fc6196821daf52d9ce5bb3080cae25db60f76bb8fd4ff7bd1ff94ce'
	'TitleImages': '1e5d5f0f8f7a27bad078b4eb915554a92f0123750f6e39abdd16ac981ef8a84c'
}

// Imdb is the base of the imdb extractors.
struct Imdb {
	extractor.Extractor
}

fn (mut x Imdb) request_graphql(opname string, variables Value) !Value {
	extensions := v({
		'persistedQuery': value.dict({
			'sha256Hash': v(gql_hashes[opname])
			'version':    v(1)
		})
	})
	params := v({
		'operationName': opname
		'variables':     util.json_dumps(variables)
		'extensions':    util.json_dumps(extensions)
	})
	headers := {
		'Accept':               'application/graphql+json, application/json'
		'content-type':         'application/json'
		'x-imdb-client-name':   'imdb-web-next-localized'
		'x-imdb-user-language': 'en-US'
		'x-imdb-user-country':  'US'
		'x-imdb-consent-info':  'eyJwdXJwb3NlcyI6W10sInZlbmRvcnMiOltdLCJhZ2TaWduYWwiOiJBRFVMVCIsImlzR2RwciI6dHJ1ZX0'
	}
	url := 'https://api.graphql.imdb.com/'
	return x.request_json(url, params: params, headers: headers)!
}

fn (mut x Imdb) items_images(opname string, callback fn (info Value) !) ! {
	variables := value.dict({
		'after':    v('')
		'first':    v(20)
		'firstYes': v(true)
		'id':       v(x.group(0))
		'lastYes':  v(false)
	})

	mut first := true
	for {
		data := x.request_graphql(opname, variables)!

		info := pop_info(data.at('data')!)!
		if first {
			callback(info)!
			first = false
		}

		images := info.at('images')!
		x.kwdict.set('count', images.at('total')!)
		for edge in images.at('edges')!.iter()! {
			node := edge.at('node')!
			node.delete('correctionLink')
			node.delete('reportingLink')
			node.set('num', edge.get('position').or_(v(0)))
			node.set('names', texts(node.get('names'), 'nameText', 'text')!)
			node.set('titles', texts(node.get('titles'), 'titleText', 'text')!)
			node.set('countries', texts(node.get('countries'), 'text')!)
			node.set('languages', texts(node.get('languages'), 'text')!)

			url := node.at('url')!.str()
			x.yield_directory(node)!
			x.yield_url(url, text.nameext_from_url(url, node))!
		}

		if !images.at('pageInfo', 'hasNextPage')!.truthy() {
			break
		}
		variables.set('after', images.at('pageInfo', 'endCursor')!)
	}
}

// pop_info is `data["data"].popitem()[1]`.
fn pop_info(data Value) !Value {
	if !data.is_dict() {
		return value.new_error('AttributeError', "'${data.type_name()}' object has no attribute 'popitem'")
	}
	values := data.values()
	if values.len == 0 {
		return value.new_error('KeyError', "'popitem(): dictionary is empty'")
	}
	return values.last()
}

// texts is what every item has at `keys`.
fn texts(items Value, keys ...string) ![]Value {
	mut res := []Value{}
	if items.truthy() {
		for item in items.iter()! {
			res << item.at(...keys)!
		}
	}
	return res
}

struct ImdbNameImages {
	Imdb
}

fn (mut x ImdbNameImages) items() ! {
	x.items_images('NameImages', fn [mut x] (info Value) ! {
		x.kwdict.set('name', info.at('nameText', 'text')!)
	})!
}

struct ImdbTitleImages {
	Imdb
}

fn (mut x ImdbTitleImages) items() ! {
	x.items_images('TitleImages', fn [mut x] (info Value) ! {
		x.kwdict.set('title', info.at('titleText', 'text')!)
		x.kwdict.set('year', info.at('releaseYear', 'year')!)
		x.kwdict.set('status', info.at('meta', 'publicationStatus')!)
	})!
}
