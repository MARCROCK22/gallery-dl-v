// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://sofurry.com/
module sofurry

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.expr
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?sofurry\.com'

// site is what the classes have in common.
const site = Class{
	category:         'sofurry'
	filename_fmt:     '{date:%Y-%m-%d} {id}{title:? //}{num:? //:>02}.{extension}'
	archive_fmt:      '{id}_{num}'
	root:             'https://sofurry.com'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'SofurryUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{author[handle]}']
		no_cookies:    true
		dispatch:      true
		pattern:       base_pattern + r'/u/([^/?#]+)/?(?:$|\?|#)'
		example:       'https://sofurry.com/u/USER'
		new:           fn () Site {
			return &SofurryUser{}
		}
	},
	Class{
		...site
		name:          'SofurryFolderExtractor'
		subcategory:   'folder'
		directory_fmt: ['{category}', '{user[handle]}', '{folder[name]} ({folder[id]})']
		pattern:       base_pattern + r'/u/([^/?#]+)/gallery/?\?folder=([^&#]+)([^#]*)'
		example:       'https://sofurry.com/u/USER/gallery?folder=iD'
		new:           fn () Site {
			return &SofurryFolder{}
		}
	},
	Class{
		...site
		name:          'SofurryGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{user[handle]}']
		pattern:       base_pattern + r'/u/([^/?#]+)/gallery(?:/?\?([^#]+))?'
		example:       'https://sofurry.com/u/USER/gallery'
		new:           fn () Site {
			return &SofurryGallery{}
		}
	},
	Class{
		...site
		name:          'SofurryFavoriteExtractor'
		subcategory:   'favorite'
		directory_fmt: ['{category}', '{user[handle]}', 'Likes']
		archive_fmt:   'f{user[handle]}_{id}_{num}'
		pattern:       base_pattern + r'/u/([^/?#]+)/likes(?:/?\?([^#]+))?'
		example:       'https://sofurry.com/u/USER/likes'
		new:           fn () Site {
			return &SofurryFavorite{}
		}
	},
	Class{
		...site
		name:          'SofurrySubmissionExtractor'
		subcategory:   'submission'
		directory_fmt: ['{category}', '{author[handle]}']
		pattern:       base_pattern + '/s/([^/?#]+)'
		example:       'https://sofurry.com/s/ID'
		new:           fn () Site {
			return &SofurrySubmission{}
		}
	},
]

struct Sofurry {
	extractor.Extractor
mut:
	page_start int
	per_page   int = 24
	offset     int
}

// SofurrySite is a site whose items() is submission_items().
interface SofurrySite {
	Site
mut:
	offset int
	// posts emits the IDs of submissions.
	posts(emit Emit) !
}

// submission_items is SofurryExtractor.items().
fn submission_items(mut s SofurrySite) ! {
	mut x := s.base()
	original := x.config('original', v(true)).truthy()

	mut offset := s.offset
	s.posts(fn [mut x, mut offset, original] (submission_id Value) ! {
		if offset > 0 {
			offset--
			return
		}
		data := unpack(x.request_json('${x.root}/s/${submission_id}.data')!)!
		post := data.at('routes/submission.\$id', 'data', 'submission')!

		files := post.at('content')!
		post.set('count', files.len())
		post.set('date', dt.parse_iso(post.at('publishedAt')!))

		x.yield_directory(post)!
		if original {
			if files.len() == 1 {
				file := files.idx(0)!
				post.set('extension', file.at('extension')!)
				post.set('file_id', file.at('id')!)
				post.set('file_title', file.at('title')!)
				post.set('file_description', file.at('description')!)
				post.set('meta', file.at('meta')!)
			} else {
				post.set('extension', 'zip')
			}
			post.set('filename', post.at('title')!)
			post.set('num', 0)

			url := '${x.root}/api/submission-download/${submission_id}'
			x.yield_url(url, post)!
			return
		}

		by_position := value.func('key', fn (args []Value) !Value {
			return args[0].get_or('position', 0)
		})
		for i, file in expr.sort_values(files.iter()!, by_position, false)! {
			files.set_idx(i, file)!
		}
		for i, file in files.iter()! {
			post.set('num', i + 1)
			url := file.at('displayUrl')!.str()
			post.set('file_id', file.at('id')!)
			post.set('file_title', file.at('title')!)
			post.set('file_description', file.at('description')!)
			post.set('filename', url.all_after_last('/'))
			post.set('extension', 'webp')
			post.set('meta', file.at('meta')!)
			x.yield_url(url, post)!
		}
	})!
}

fn (mut x Sofurry) skip_posts(num int) !int {
	x.offset = num % x.per_page
	x.page_start += num / x.per_page
	return num
}

fn (mut x Sofurry) pagination(url string, params Value, first Value, emit Emit) ! {
	params.set('page', x.page_start)
	params.set('per_page', '24')

	mut subs := first
	if subs.is_none() || x.page_start > 0 {
		subs = x.request_json(url, params: params)!.at('submissions')!
	}

	for {
		for submission in subs.at('data')!.iter()! {
			emit(submission.at('id')!)!
		}

		if !subs.get('hasNextPage').truthy() {
			break
		}
		params.set('page', params.get('page').int() + 1)

		subs = x.request_json(url, params: params)!.at('submissions')!
	}
}

fn (mut x Sofurry) profile_data(handle string) !Value {
	return x.cache('sofurry._profile_data-${handle}', fn [mut x, handle] () !Value {
		url := '${x.root}/u/${handle}/gallery.data?_routes=profile'
		return unpack(x.request_json(url)!)!.at('profile', 'data')!
	})!
}

fn unpack(pack Value) !Value {
	return resolve(pack, pack.idx(0)!)!
}

fn resolve(pack Value, item Value) !Value {
	if item.is_dict() {
		res := value.new_dict()
		for key, val in item.items() {
			name := pack.idx(int(v(value.slice(key, 1)).to_int()!.int()))!.str()
			res.set(name, resolve_index(pack, val)!)
		}
		return res
	}
	if item.is_list() {
		res := value.new_list()
		for val in item.arr() {
			res.push(resolve_index(pack, val)!)
		}
		return res
	}
	return item
}

fn resolve_index(pack Value, index Value) !Value {
	i := int(index.int())
	return if i > 0 { resolve(pack, pack.idx(i)!)! } else { value.none_ }
}

struct SofurryUser {
	Sofurry
}

fn (mut x SofurryUser) items() ! {
	base := '${x.root}/u/${x.group(0)}/'
	x.dispatch_extractors([
		['SofurryGalleryExtractor', base + 'gallery'],
		['SofurryFavoriteExtractor', base + 'likes'],
	], default: ['gallery'])!
}

struct SofurryFolder {
	Sofurry
}

fn (mut x SofurryFolder) items() ! {
	submission_items(mut x)!
}

fn (mut x SofurryFolder) posts(emit Emit) ! {
	handle := x.group(0)
	folder_id := x.group(1)

	data := x.profile_data(handle)!
	mut found := value.none_
	for folder in data.at('folders')!.iter()! {
		if folder.at('id')! == v(folder_id) {
			found = folder
			break
		}
	}
	if found.is_none() {
		return exception.not_found('folder')
	}
	x.kwdict.set('folder', found)
	x.kwdict.set('user', data.at('profile')!)

	url := x.root + '/api/profile'
	params := text.parse_query(x.group(2))
	params.set('handle', handle)
	params.set('tab', 'folder')
	params.set('folder_id', folder_id)
	x.pagination(url, params, value.none_, emit)!
}

struct SofurryGallery {
	Sofurry
}

fn (mut x SofurryGallery) items() ! {
	submission_items(mut x)!
}

fn (mut x SofurryGallery) posts(emit Emit) ! {
	handle := x.group(0)

	data := x.profile_data(handle)!
	x.kwdict.set('user', data.at('profile')!)

	url := x.root + '/api/profile'
	params := text.parse_query(x.group(1))
	params.set('handle', handle)
	params.set('tab', 'gallery')
	x.pagination(url, params, data.at('gallery')!, emit)!
}

struct SofurryFavorite {
	Sofurry
}

fn (mut x SofurryFavorite) items() ! {
	submission_items(mut x)!
}

fn (mut x SofurryFavorite) posts(emit Emit) ! {
	handle := x.group(0)
	x.kwdict.set('user', x.profile_data(handle)!.at('profile')!)

	url := x.root + '/api/profile'
	params := text.parse_query(x.group(1))
	params.set('handle', handle)
	params.set('tab', 'likes')
	x.pagination(url, params, value.none_, emit)!
}

struct SofurrySubmission {
	Sofurry
}

fn (mut x SofurrySubmission) items() ! {
	submission_items(mut x)!
}

// upstream: skip_posts = None
fn (mut x SofurrySubmission) skip_posts(num int) !int {
	return 0
}

fn (mut x SofurrySubmission) posts(emit Emit) ! {
	emit(v(x.group(0)))!
}
