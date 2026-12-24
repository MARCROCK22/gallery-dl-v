// Copyright 2024-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://agn.ph/
module agnph

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }
import gallery_dl.xml

const base_pattern = r'(?:https?://)?agn\.ph'

// site is what the classes have in common.
const site = Class{
	category:     'agnph'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	root:         'https://agn.ph'
}

pub const classes = [
	Class{
		...site
		name:          'AgnphTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'/gallery/post/(?:\?([^#]+))?$'
		example:       'https://agn.ph/gallery/post/?search=TAG'
		new:           fn () Site {
			return &AgnphTag{}
		}
	},
	Class{
		...site
		name:        'AgnphPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/gallery/post/show/(\d+)'
		example:     'https://agn.ph/gallery/post/show/12345/'
		new:         fn () Site {
			return &AgnphPost{}
		}
	},
]

const tag_types = {
	'a': 'artist'
	'b': 'copyright'
	'c': 'character'
	'd': 'species'
	'm': 'general'
}

struct Agnph {
	booru.BooruExtractor
}

fn (mut x Agnph) init() ! {
	x.page_start = 1
	x.per_page = 45
	x.cookies.set('confirmed_age', 'true', 'agn.ph')
}

fn (mut x Agnph) prepare(post Value) ! {
	post.set('date', dt.parse_ts(post.at('created_at')!))
	post.set('status', text.strip(post.at('status')!.as_str('strip')!))
	has_children := post.at('has_children')!
	if !has_children.is_str() {
		return value.new_error('TypeError', "argument of type 'NoneType' is not iterable")
	}
	post.set('has_children', has_children.s.contains('true'))
}

fn xml_to_dict(root &xml.Element) Value {
	post := new_dict()
	for element in root.children {
		post.set(element.tag, if content := element.text { v(content) } else { value.none_ })
	}
	return post
}

fn (mut x Agnph) pagination(url string, params Value, emit Emit) ! {
	params.set('api', 'xml')
	mut page := i64(x.page_start)
	if params.has('page') {
		page += text.parse_int(params.get('page')) - 1
	}
	params.set('page', page)

	for {
		root := x.request_xml(url, params: params)!

		for post in root.children {
			emit(xml_to_dict(post))!
		}

		attrib := v(root.attrib)
		if attrib.at('offset')!.to_int()!.int() + root.len() >= attrib.at('count')!.to_int()!.int() {
			return
		}

		page++
		params.set('page', page)
	}
}

fn (mut x Agnph) html(post Value) !string {
	url := '${x.root}/gallery/post/show/${post.at('id')!}/'
	return x.request(url)!.text()
}

fn (mut x Agnph) tags(post Value, page string) ! {
	tag_container := text.extr(page, '<ul class="taglist">', '<h3>Statistics</h3>')
	if tag_container == '' {
		return
	}

	mut tags := map[string][]string{}
	pattern := re.re('class="(.)typetag">([^<]+)')
	for m in pattern.findall_groups(tag_container) {
		tags[m[0]] << text.unquote(m[1]).replace(' ', '_')
	}
	for key, val in tags {
		name := tag_types[key] or { return value.new_error('KeyError', value.str_repr(key)) }
		post.set('tags_' + name, val.join(' '))
	}
}

struct AgnphTag {
	Agnph
mut:
	params Value
}

fn (mut x AgnphTag) setup() ! {
	x.params = text.parse_query(x.group(0))
}

fn (mut x AgnphTag) items() ! {
	booru.items(mut x)!
}

fn (mut x AgnphTag) metadata() !Value {
	return value.dict({
		'search_tags': x.params.get_or('search', '')
	})
}

fn (mut x AgnphTag) posts(emit Emit) ! {
	url := x.root + '/gallery/post/'
	x.pagination(url, x.params.copy(), emit)!
}

struct AgnphPost {
	Agnph
}

fn (mut x AgnphPost) items() ! {
	booru.items(mut x)!
}

fn (mut x AgnphPost) posts(emit Emit) ! {
	url := '${x.root}/gallery/post/show/${x.group(0)}/?api=xml'
	emit(xml_to_dict(x.request_xml(url)!))!
}
