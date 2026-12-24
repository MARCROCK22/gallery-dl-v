// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://nozomi.la/
module nozomi

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

// site is what the classes have in common.
const site = Class{
	category:     'nozomi'
	filename_fmt: '{postid} {dataid}.{extension}'
	root:         'https://nozomi.la'
}

pub const classes = [
	Class{
		...site
		name:        'NozomiPostExtractor'
		subcategory: 'post'
		archive_fmt: '{dataid}'
		pattern:     r'(?:https?://)?nozomi\.la/post/(\d+)'
		example:     'https://nozomi.la/post/12345.html'
		new:         fn () Site {
			return &NozomiPost{}
		}
	},
	Class{
		...site
		name:        'NozomiIndexExtractor'
		subcategory: 'index'
		archive_fmt: '{dataid}'
		pattern:     r'(?:https?://)?nozomi\.la/(?:(index(?:-Popular)?)-(\d+)\.html)?(?:$|#|\?)'
		example:     'https://nozomi.la/index-1.html'
		new:         fn () Site {
			return &NozomiIndex{}
		}
	},
	Class{
		...site
		name:          'NozomiTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{dataid}'
		pattern:       r'(?:https?://)?nozomi\.la/tag/([^/?#]+)-(\d+)\.'
		example:       'https://nozomi.la/tag/TAG-1.html'
		new:           fn () Site {
			return &NozomiTag{}
		}
	},
	Class{
		...site
		name:          'NozomiSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags:J }']
		archive_fmt:   't_{search_tags}_{dataid}'
		pattern:       r'(?:https?://)?nozomi\.la/search\.html\?q=([^&#]+)'
		example:       'https://nozomi.la/search.html?q=QUERY'
		new:           fn () Site {
			return &NozomiSearch{}
		}
	},
]

const domain = 'gold-usergeneratedcontent.net'

// decode_nozomi emits the 32-bit numbers of a .nozomi file.
fn decode_nozomi(n []u8, emit Emit) ! {
	for i := 0; i < n.len; i += 4 {
		if i + 3 >= n.len {
			return value.new_error('IndexError', 'index out of range')
		}
		emit(v((i64(n[i]) << 24) + (i64(n[i + 1]) << 16) + (i64(n[i + 2]) << 8) + i64(n[i + 3])))!
	}
}

// NozomiSite is a site whose items() is items().
interface NozomiSite {
	Site
mut:
	common() &Nozomi
	metadata() !Value
	// posts emits the IDs of posts.
	posts(emit Emit) !
}

// Nozomi is the base of the nozomi extractors.
struct Nozomi {
	extractor.Extractor
mut:
	nozomi string
	pnum   string
	// offset is how many posts to skip.
	offset i64
}

fn (mut x Nozomi) common() &Nozomi {
	return unsafe { &x }
}

fn (mut x Nozomi) init() ! {
	x.session.headers.set('Origin', x.root)
}

fn items(mut s NozomiSite) ! {
	mut x := s.common()
	data := s.metadata()!

	s.posts(fn [mut x, data] (id Value) ! {
		if x.offset > 0 {
			x.offset--
			return
		}
		post_id := id.str()
		url := 'https://j.${domain}/post/${path_of(post_id)!}/${post_id}.json'
		response := x.request(url, fatal: .no)!

		if response.status >= 400 {
			x.log.warning("Skipping post ${post_id} ('${response.status} ${response.reason}')")
			return
		}

		post := response.json()!
		post.set('tags', list_of(post.get('general'))!)
		post.set('artist', list_of(post.get('artist'))!)
		post.set('copyright', list_of(post.get('copyright'))!)
		post.set('character', list_of(post.get('character'))!)

		date := post.get('date')
		post.set('date', if date.is_str() { dt.parse_iso(date.s + ':00') } else { dt.none_ })

		post.update(data)

		images := post.at('imageurls')!
		for key in ['general', 'imageurl', 'imageurls'] {
			post.delete(key)
		}

		x.yield_directory(post)!
		for i, image in images.iter()! {
			post.set('num', i + 1)
			did := image.at('dataid')!.str()
			post.set('filename', did)
			post.set('dataid', did)
			video := image.get('is_video').truthy()
			post.set('is_video', video)

			mut ext := image.at('type')!.str()
			mut subdomain := 'w'
			if video {
				subdomain = 'v'
			} else if ext == 'gif' {
				subdomain = 'g'
			} else {
				ext = 'webp'
			}

			post.set('extension', ext)
			file_url := 'https://${subdomain}.${domain}/${path_of(did)!}/${did}.${ext}'
			post.set('url', file_url)
			x.yield_url(file_url, post)!
		}
	})!
}

// path_of is the directory of a file: '3/12' for '...123'.
fn path_of(id string) !string {
	if id == '' {
		return value.new_error('IndexError', 'string index out of range')
	}
	return value.slice(id, -1) + '/' + value.slice(id, -3, -1)
}

// list_of are the names of tags.
fn list_of(src Value) !Value {
	if !src.truthy() {
		return value.tuple([]Value{})
	}
	mut names := []Value{}
	for x in src.iter()! {
		names << x.at('tagname_display')!
	}
	return v(names)
}

fn (mut x Nozomi) metadata() !Value {
	return value.new_dict()
}

fn (mut x Nozomi) posts(emit Emit) ! {
	pnum := x.offset / 64 + text.parse_int(x.pnum, 1)
	x.offset %= 64
	x.pagination('https://n.nozomi.la' + x.nozomi, pnum, emit)!
}

fn (mut x Nozomi) pagination(url string, pnum i64, emit Emit) ! {
	mut offset := (pnum - 1) * 256

	for {
		headers := {
			'Range': 'bytes=${offset}-${offset + 255}'
		}
		response := x.request(url, headers: headers) or {
			if exc := exception.get(err) {
				if exc.kind.is_a(.http) && exc.status == 416 { // Requested Range Not Satisfiable
					break
				}
			}
			return err
		}
		decode_nozomi(response.content()!, emit)!

		offset += 256
		cr := response.headers.get_or('Content-Range', '').all_after_last('/')
		if text.parse_int(cr, offset) <= offset {
			break
		}
	}
}

fn (mut x Nozomi) skip_posts(num int) !int {
	x.offset = num
	return num
}

// NozomiPost is the extractor for individual posts on nozomi.la.
struct NozomiPost {
	Nozomi
mut:
	post_id string
}

fn (mut x NozomiPost) setup() ! {
	x.post_id = x.group(0)
}

// upstream: skip_posts = None
fn (mut x NozomiPost) skip_posts(num int) !int {
	return 0
}

fn (mut x NozomiPost) items() ! {
	items(mut x)!
}

fn (mut x NozomiPost) posts(emit Emit) ! {
	emit(v(x.post_id))!
}

// NozomiIndex is the extractor for the nozomi.la index.
struct NozomiIndex {
	Nozomi
}

fn (mut x NozomiIndex) setup() ! {
	index := x.group(0)
	x.pnum = x.group(1)
	x.nozomi = '/${if index != '' { index } else { 'index' }}.nozomi'
}

fn (mut x NozomiIndex) items() ! {
	items(mut x)!
}

// NozomiTag is the extractor for posts from tag searches on nozomi.la.
struct NozomiTag {
	Nozomi
mut:
	tags_ string
}

fn (mut x NozomiTag) setup() ! {
	x.pnum = x.group(1)
	x.tags_ = text.unquote(x.group(0))
	x.nozomi = '/nozomi/${x.tags_}.nozomi'
}

fn (mut x NozomiTag) items() ! {
	items(mut x)!
}

fn (mut x NozomiTag) metadata() !Value {
	return value.dict({
		'search_tags': v(x.tags_)
	})
}

// NozomiSearch is the extractor for search results on nozomi.la.
struct NozomiSearch {
	Nozomi
mut:
	tags_ []string
}

fn (mut x NozomiSearch) setup() ! {
	x.tags_ = text.split_ws(text.unquote(x.group(0)))
}

fn (mut x NozomiSearch) items() ! {
	items(mut x)!
}

fn (mut x NozomiSearch) metadata() !Value {
	return value.dict({
		'search_tags': v(x.tags_)
	})
}

// ids are the numbers of a .nozomi file.
fn (mut x NozomiSearch) ids(path string) !map[i64]bool {
	url := 'https://j.${domain}/${path}.nozomi'
	content := x.request(url)!.content()!
	mut ids := map[i64]bool{}
	for id in value.collect(fn [content] (emit Emit) ! {
		decode_nozomi(content, emit)!
	})! {
		ids[id.int()] = true
	}
	return ids
}

fn (mut x NozomiSearch) posts(emit Emit) ! {
	mut result := map[i64]bool{}
	mut positive := []string{}
	mut negative := []string{}

	for tag in x.tags_ {
		quoted := text.quote(tag.replace('/', ''))
		if tag[0] == `-` {
			negative << quoted
		} else {
			positive << quoted
		}
	}

	for i, tag in positive {
		ids := x.ids('nozomi/' + tag)!
		if i == 0 {
			result = ids.clone()
		} else {
			for id in result.keys() {
				if id !in ids {
					result.delete(id)
				}
			}
		}
	}

	if positive.len == 0 {
		result = x.ids('index')!
	}
	for tag in negative {
		for id, _ in x.ids('nozomi/' + tag[1..])! {
			result.delete(id)
		}
	}

	mut sorted := result.keys()
	sorted.sort(a > b)
	for id in sorted {
		emit(v(id))!
	}
}
