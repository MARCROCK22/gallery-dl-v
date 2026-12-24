// Copyright 2020-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Moebooru based sites
module moebooru

import gallery_dl.dt
import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.extractor.booru
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, dict, new_list, v }

const family = extractor.new_family('moebooru', [
	Instance{
		category: 'yandere'
		root:     'https://yande.re'
		pattern:  r'yande\.re'
	},
	Instance{
		category: 'konachan'
		root:     'https://konachan.com'
		pattern:  r'konachan\.(?:com|net)'
	},
	Instance{
		category: 'sakugabooru'
		root:     'https://www.sakugabooru.com'
		pattern:  r'(?:www\.)?sakugabooru\.com'
	},
	Instance{
		category: 'lolibooru'
		root:     'https://lolibooru.moe'
		pattern:  r'lolibooru\.moe'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'moebooru'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'MoebooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'/post\?(?:[^&#]*&)*tags=([^&#]*)'
		example:       'https://yande.re/post?tags=TAG'
		new:           fn () Site {
			return &MoebooruTag{}
		}
	},
	Class{
		...site
		name:          'MoebooruPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       r'/pool/show/(\d+)'
		example:       'https://yande.re/pool/show/12345'
		new:           fn () Site {
			return &MoebooruPool{}
		}
	},
	Class{
		...site
		name:        'MoebooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     r'/post/show/(\d+)'
		example:     'https://yande.re/post/show/12345'
		new:         fn () Site {
			return &MoebooruPost{}
		}
	},
	Class{
		...site
		name:          'MoebooruPopularExtractor'
		subcategory:   'popular'
		directory_fmt: ['{category}', 'popular', '{scale}', '{date}']
		archive_fmt:   'P_{scale[0]}_{date}_{id}'
		pattern:       r'/post/popular_(by_(?:day|week|month)|recent)(?:\?([^#]*))?'
		example:       'https://yande.re/post/popular_by_month?year=YYYY&month=MM'
		new:           fn () Site {
			return &MoebooruPopular{}
		}
	},
]

// MoebooruExtractor is embedded in the struct of a Moebooru site.
pub struct MoebooruExtractor {
	booru.BooruExtractor
}

pub fn (mut x MoebooruExtractor) init() ! {
	x.page_start = 1
}

pub fn (mut x MoebooruExtractor) prepare(post Value) ! {
	post.set('date', dt.parse_ts(post.at('created_at')!))
}

pub fn (mut x MoebooruExtractor) html(post Value) !string {
	url := '${x.root}/post/show/${post.at('id')!}'
	return x.request(url)!.text()
}

pub fn (mut x MoebooruExtractor) tags(post Value, page string) ! {
	tag_container := text.extr(page, '<ul id="tag-', '</ul>')
	if tag_container == '' {
		return
	}

	mut tags := map[string][]string{}
	pattern := re.re(r"tag-type-([^\x22' ]+).*?[?;]tags=([^\x22'+]+)")
	for tag in pattern.findall_groups(tag_container) {
		tags[tag[0]] << text.unquote(tag[1])
	}
	for key, val in tags {
		post.set('tags_' + key, val.join(' '))
	}
}

pub fn (mut x MoebooruExtractor) notes(post Value, page string) ! {
	note_container := text.extr(page, 'id="note-container"', '<img ')
	if note_container == '' {
		return
	}

	notes := new_list()
	post.set('notes', notes)
	for note in note_container.split('class="note-box"')[1..] {
		mut extr := text.extract_from(note)
		width := v(extr.get('width:', 'p')).to_int()!
		height := v(extr.get('height:', 'p')).to_int()!
		top := v(extr.get('top:', 'p')).to_int()!
		left := v(extr.get('left:', 'p')).to_int()!
		id := v(extr.get('id="note-body-', '"')).to_int()!
		notes.push(dict({
			'width':  width
			'height': height
			'y':      top
			'x':      left
			'id':     id
			'body':   v(text.unescape(text.remove_html(extr.get('>', '</div>'))))
		}))
	}
}

pub fn (mut x MoebooruExtractor) pagination(url string, params Value, emit Emit) ! {
	mut page := x.page_start
	params.set('page', page)
	params.set('limit', x.per_page)

	for {
		posts := x.request_json(url, params: params)!
		for post in posts.iter()! {
			emit(post)!
		}

		if posts.len() < x.per_page {
			return
		}
		page++
		params.set('page', page)
	}
}

pub struct MoebooruTag {
	MoebooruExtractor
pub mut:
	tags_ string
}

pub fn (mut x MoebooruTag) setup() ! {
	x.tags_ = text.unquote(x.group(-1).replace('+', ' '))
}

fn (mut x MoebooruTag) items() ! {
	booru.items(mut x)!
}

pub fn (mut x MoebooruTag) metadata() !Value {
	return dict({
		'search_tags': v(x.tags_)
	})
}

fn (mut x MoebooruTag) posts(emit Emit) ! {
	params := dict({
		'tags': v(x.tags_)
	})
	x.pagination(x.root + '/post.json', params, emit)!
}

pub struct MoebooruPool {
	MoebooruExtractor
pub mut:
	pool_id string
}

pub fn (mut x MoebooruPool) setup() ! {
	x.pool_id = x.group(-1)
}

fn (mut x MoebooruPool) items() ! {
	booru.items(mut x)!
}

pub fn (mut x MoebooruPool) metadata() !Value {
	if x.config('metadata').truthy() {
		url := '${x.root}/pool/show/${x.pool_id}.json'
		pool := x.request_json(url)!
		pool.set('name', pool.at('name')!.as_str('replace')!.replace('_', ' '))
		pool.delete('posts')
		return dict({
			'pool': pool
		})
	}
	return dict({
		'pool': v(text.parse_int(x.pool_id))
	})
}

fn (mut x MoebooruPool) posts(emit Emit) ! {
	params := dict({
		'tags': v('pool:' + x.pool_id)
	})
	x.pagination(x.root + '/post.json', params, emit)!
}

pub struct MoebooruPost {
	MoebooruExtractor
}

fn (mut x MoebooruPost) items() ! {
	booru.items(mut x)!
}

fn (mut x MoebooruPost) posts(emit Emit) ! {
	params := dict({
		'tags': v('id:' + x.group(-1))
	})
	for post in x.request_json(x.root + '/post.json', params: params)!.iter()! {
		emit(post)!
	}
}

pub struct MoebooruPopular {
	MoebooruExtractor
pub mut:
	scale  string
	query  string
	params Value
}

pub fn (mut x MoebooruPopular) setup() ! {
	x.scale = x.group(-2)
	x.query = x.group(-1)
}

fn (mut x MoebooruPopular) items() ! {
	booru.items(mut x)!
}

pub fn (mut x MoebooruPopular) metadata() !Value {
	params := text.parse_query(x.query)
	x.params = params

	mut date := if params.has('year') {
		zfill(params.get('year').str(), 4) + '-' + zfill(params.get_or('month', '01').str(), 2) +
			'-' + zfill(params.get_or('day', '01').str(), 2)
	} else {
		isoformat(dt.today())
	}

	mut scale := x.scale
	if scale.starts_with('by_') {
		scale = scale[3..]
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

pub fn (mut x MoebooruPopular) posts(emit Emit) ! {
	url := '${x.root}/post/popular_${x.scale}.json'
	for post in x.request_json(url, params: x.params)!.iter()! {
		emit(post)!
	}
}

// isoformat is date.isoformat().
fn isoformat(date value.DateTime) string {
	return date.isoformat('T').all_before('T')
}

// zfill is Python's f'{s:>0N}'.
fn zfill(s string, n int) string {
	missing := n - s.len_utf8()
	return if missing > 0 { '0'.repeat(missing) + s } else { s }
}
