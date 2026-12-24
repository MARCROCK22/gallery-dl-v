// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Gelbooru Beta 0.2 sites
module gelbooru_v02

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.extractor.booru
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, new_dict, new_list, v }
import gallery_dl.xml

const family = extractor.new_family('gelbooru_v02', [
	Instance{
		category: 'rule34'
		root:     'https://rule34.xxx'
		pattern:  r'(?:www\.)?rule34\.xxx'
		info:     dict({
			'root-api':         v('https://api.rule34.xxx')
			'request-interval': v(1.0)
		})
	},
	Instance{
		category: 'safebooru'
		root:     'https://safebooru.org'
		pattern:  r'safebooru\.org'
	},
	Instance{
		category: 'tbib'
		root:     'https://tbib.org'
		pattern:  r'tbib\.org'
	},
	Instance{
		category: 'hypnohub'
		root:     'https://hypnohub.net'
		pattern:  r'hypnohub\.net'
	},
	Instance{
		category: 'xbooru'
		root:     'https://xbooru.com'
		pattern:  r'xbooru\.com'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'gelbooru_v02'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'GelbooruV02TagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'/index\.php\?page=post&s=list&tags=([^&#]*)'
		example:       'https://safebooru.org/index.php?page=post&s=list&tags=TAG'
		new:           fn () Site {
			return &GelbooruV02Tag{}
		}
	},
	Class{
		...site
		name:          'GelbooruV02PoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       r'/index\.php\?page=pool&s=show&id=(\d+)'
		example:       'https://safebooru.org/index.php?page=pool&s=show&id=12345'
		new:           fn () Site {
			return &GelbooruV02Pool{}
		}
	},
	Class{
		...site
		name:          'GelbooruV02FavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', 'favorites', '{favorite_id}']
		archive_fmt:   'f_{favorite_id}_{id}'
		pattern:       r'/index\.php\?page=favorites&s=view&id=(\d+)'
		example:       'https://safebooru.org/index.php?page=favorites&s=view&id=12345'
		new:           fn () Site {
			return &GelbooruV02Favorite{}
		}
	},
	Class{
		...site
		name:        'GelbooruV02PostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     r'/index\.php\?page=post&s=view&id=(\d+)'
		example:     'https://safebooru.org/index.php?page=post&s=view&id=12345'
		new:         fn () Site {
			return &GelbooruV02Post{}
		}
	},
]

pub struct GelbooruV02 {
	booru.BooruExtractor
pub mut:
	root_api string
	api_key  Value
	user_id  Value
}

pub fn (mut x GelbooruV02) setup() ! {
	interval := x.config_instance('request-interval')
	x.request_interval = if !interval.truthy() {
		''
	} else if interval.is_list() {
		interval.join('-')
	} else {
		interval.str()
	}
	x.root_api = x.config_instance('root-api').or_(v(x.root)).str()
}

pub fn (mut x GelbooruV02) init() ! {
	api_key := x.config('api-key')
	if api_key.truthy() {
		if api_key.contains('&') {
			creds := text.parse_query(api_key.str())
			x.api_key = creds.at('api_key')!
			x.user_id = creds.at('user_id')!
		} else {
			x.api_key = api_key
			x.user_id = x.config('user-id')
		}
	}
}

pub fn (mut x GelbooruV02) import_blacklist() !Value {
	x.log.info('Importing account blacklist')
	url := x.root + '/index.php?page=account&s=options'
	page := x.request(url)!.text()
	tags := text.unescape(text.extr(page, '<textarea', '</textarea>'))
	start := (tags.index('>') or { -1 }) + 1
	return v(text.split_ws(tags[start..]))
}

fn (mut x GelbooruV02) api_request(params Value) !&xml.Element {
	if !x.api_key.is_none() {
		params.set('api_key', x.api_key)
		params.set('user_id', x.user_id)
	}

	url := x.root_api + '/index.php?page=dapi&s=post&q=index'
	root := x.request_xml(url, params: params)!

	if root.tag == 'error' {
		msg := root.text or {
			return value.new_error('AttributeError', "'NoneType' object has no attribute 'lower'")
		}
		if text.lower(msg).starts_with('missing authentication') {
			return exception.auth_required(["'api-key' & 'user-id'"],
				resource: 'the API'
				message:  msg
			)
		}
		return exception.abort("'${msg}'")
	}

	return root
}

fn (mut x GelbooruV02) pagination(params Value, emit Emit) ! {
	mut pid := x.page_start
	params.set('pid', pid)
	params.set('limit', x.per_page)

	mut post := value.none_
	mut total := i64(0)
	mut counted := false
	mut count := i64(x.page_start * x.per_page)

	for {
		root := x.api_request(params) or {
			if exception.name(err) != 'ParseError' || !params.has('tags') || post.is_none() {
				return err
			}
			mut taglist := text.split_ws(params.get('tags').str()).filter(!it.starts_with('id:<'))
			taglist << 'id:<' + post.at('id')!.str()
			params.set('tags', taglist.join(' '))
			pid = 0
			params.set('pid', pid)
			continue
		}

		if !counted {
			counted = true
			total = x.total(root) or {
				x.log.debug('Failed to get total number of posts (${exception.name(err)}: ${err.msg()})')
				0
			}
		}

		post = value.none_
		for child in root.children {
			post = v(child.attrib)
			emit(post)!
		}

		num := root.len()
		count += num
		if num < x.per_page {
			if total == 0 || count >= total {
				return
			}
			if num == 0 {
				x.log.debug('Empty response - Retrying')
				continue
			}
		}

		pid++
		params.set('pid', pid)
	}
}

// total gets the total number of posts, and makes it a part of the metadata.
fn (mut x GelbooruV02) total(root &xml.Element) !i64 {
	total := v(root.attrib).at('count')!.to_int()!
	x.kwdict.set('total', total)
	if x.kwdict.has('search_tags') {
		x.kwdict.set('search_count', total)
	}
	x.log.debug('${total} posts in total')
	return total.int()
}

fn (mut x GelbooruV02) pagination_html(params Value, emit Emit) ! {
	url := x.root + '/index.php'
	mut pid := x.page_start * x.per_page
	params.set('pid', pid)

	data := new_dict()
	find_ids := re.re(r'\sid="p(\d+)')

	for {
		page := x.request(url, params: params)!.text()
		pids := find_ids.findall(page)

		for id in pids {
			data.set('id', id)
			for post in x.api_request(data)!.children {
				emit(v(post.attrib))!
			}
		}

		if pids.len < x.per_page {
			return
		}
		pid += x.per_page
		params.set('pid', pid)
	}
}

pub fn (mut x GelbooruV02) file_url(post Value) !Value {
	url := post.at('file_url')!
	return match x.category {
		'rule34' { v(file_url_rule34(post, url.str())) }
		'hypnohub' { v('${value.slice(url.str(), 0, 20)}/${value.slice(url.str(), 20)}') }
		else { url }
	}
}

// V bug: https://github.com/vlang/v/issues/35901 (`[original]`, if it had the name of a variable
// of an earlier function)
fn file_url_rule34(post Value, original string) string {
	if text.ext_from_url(original) in util.exts_video {
		return original
	}
	_, _, path := text.partition(original, '.')
	post.set('_fallback', [original])
	post.set('file_url', 'https://wimg.' + path)
	return 'https://wimg.' + path
}

pub fn (mut x GelbooruV02) prepare(post Value) ! {
	post.set('tags', text.strip(post.at('tags')!.as_str('strip')!))
	post.set('date', dt.parse(post.at('created_at')!, '%a %b %d %H:%M:%S %z %Y'))
}

pub fn (mut x GelbooruV02) html(post Value) !string {
	if x.category == 'rule34' {
		return ''
	}
	url := '${x.root}/index.php?page=post&s=view&id=${post.at('id')!}'
	return x.request(url)!.text()
}

pub fn (mut x GelbooruV02) tags(post Value, page string) ! {
	if x.category == 'rule34' {
		x.tags_rule34(post)!
		return
	}

	mut tag_container := text.extr(page, '<ul id="tag-', '</ul>')
	if tag_container == '' {
		tag_container = text.extr(page, '<ul class="tag-', '</ul>')
	}
	if tag_container == '' {
		return
	}

	mut tags := map[string][]string{}
	pattern := re.re('(?s)tag-type-([^"\' ]+).*?[?;]tags=([^"\'&]+)')
	for m in pattern.findall_groups(tag_container) {
		tags[m[0]] << text.unescape(text.unquote(m[1]))
	}
	for key, val in tags {
		post.set('tags_' + key, val.join(' '))
	}
}

fn (mut x GelbooruV02) tags_rule34(post Value) ! {
	url := x.root_api + '/index.php?page=dapi&s=post&q=index'
	params := dict({
		'json':    v('1')
		'fields':  v('tag_info')
		'id':      post.at('id')!
		'api_key': x.api_key
		'user_id': x.user_id
	})
	data := x.request_json(url, params: params)!

	mut tags := map[string][]string{}
	for tag in data.idx(0)!.at('tag_info')!.iter()! {
		mut tag_type := tag.at('type')!.str()
		if tag_type == 'tag' {
			tag_type = 'general'
		}
		tags[tag_type] << tag.at('tag')!.str()
	}
	for key, val in tags {
		post.set('tags_' + key, val.join(' '))
	}
}

pub fn (mut x GelbooruV02) notes(post Value, page string) ! {
	note_container := text.extr(page, 'id="note-container"', '<img ')
	if note_container == '' {
		return
	}

	notes := new_list()
	post.set('notes', notes)
	for note in note_container.split('class="note-box"')[1..] {
		mut extr := text.extract_from(note)
		data := new_dict()
		data.set('width', v(extr.get('width:', 'p')).to_int()!)
		data.set('height', v(extr.get('height:', 'p')).to_int()!)
		data.set('y', v(extr.get('top:', 'p')).to_int()!)
		data.set('x', v(extr.get('left:', 'p')).to_int()!)
		data.set('id', v(extr.get('id="note-body-', '"')).to_int()!)
		data.set('body', text.unescape(text.remove_html(extr.get('>', '</div>'))))
		notes.push(data)
	}
}

// tag_params are the parameters for a search of the tags in the URL.
pub fn (mut x GelbooruV02) tag_params() Value {
	mut tags := text.unquote(x.group(-1).replace('+', ' '))
	x.kwdict.set('search_tags', tags)

	if tags == 'all' {
		tags = ''
	}
	return dict({
		'tags': v(tags)
	})
}

struct GelbooruV02Tag {
	GelbooruV02
}

fn (mut x GelbooruV02Tag) items() ! {
	booru.items(mut x)!
}

fn (mut x GelbooruV02Tag) posts(emit Emit) ! {
	x.pagination(x.tag_params(), emit)!
}

struct GelbooruV02Pool {
	GelbooruV02
mut:
	pool_id  string
	post_ids []string
}

fn (mut x GelbooruV02Pool) setup() ! {
	x.GelbooruV02.setup()!
	x.pool_id = x.group(-1)
}

fn (mut x GelbooruV02Pool) init() ! {
	x.GelbooruV02.init()!
	if x.category == 'rule34' {
		x.per_page = 45
	}
}

fn (mut x GelbooruV02Pool) items() ! {
	booru.items(mut x)!
}

fn (mut x GelbooruV02Pool) skip_files(num int) !int {
	x.page_start += num
	return num
}

fn (mut x GelbooruV02Pool) metadata() !Value {
	url := '${x.root}/index.php?page=pool&s=show&id=${x.pool_id}'
	page := x.request(url)!.text()

	name, pos := text.extract(page, '<h4>Pool: ', '</h4>')
	if name == '' {
		return exception.not_found('pool')
	}
	x.post_ids = text.extract_iter(page, 'class="thumb" id="p', '"', pos)

	return dict({
		'pool':      v(text.parse_int(x.pool_id))
		'pool_name': v(text.unescape(name))
	})
}

fn (mut x GelbooruV02Pool) posts(emit Emit) ! {
	if x.category == 'rule34' {
		x.posts_pages(emit)!
		return
	}
	params := new_dict()
	for id in x.post_ids#[x.page_start..] {
		params.set('id', id)
		for post in x.api_request(params)!.children {
			emit(v(post.attrib))!
		}
	}
}

fn (mut x GelbooruV02Pool) posts_pages(emit Emit) ! {
	x.pagination_html(dict({
		'page': v('pool')
		's':    v('show')
		'id':   v(x.pool_id)
	}), emit)!
}

struct GelbooruV02Favorite {
	GelbooruV02
mut:
	favorite_id string
}

fn (mut x GelbooruV02Favorite) init() ! {
	x.GelbooruV02.init()!
	x.per_page = 50
}

fn (mut x GelbooruV02Favorite) items() ! {
	booru.items(mut x)!
}

fn (mut x GelbooruV02Favorite) metadata() !Value {
	x.favorite_id = x.group(-1)
	return dict({
		'favorite_id': v(text.parse_int(x.favorite_id))
	})
}

fn (mut x GelbooruV02Favorite) posts(emit Emit) ! {
	x.pagination_html(dict({
		'page': v('favorites')
		's':    v('view')
		'id':   v(x.favorite_id)
	}), emit)!
}

struct GelbooruV02Post {
	GelbooruV02
}

fn (mut x GelbooruV02Post) items() ! {
	booru.items(mut x)!
}

fn (mut x GelbooruV02Post) posts(emit Emit) ! {
	x.pagination(dict({
		'id': v(x.group(-1))
	}), emit)!
}
