// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://whitekitten.art/
module whitekitten

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.text
import gallery_dl.value { Emit, Value, dict, new_list, v }

const base_pattern = r'(?:https?://)?(?:www\.)?whitekitten\.art'

// site is what the classes have in common.
const site = Class{
	category:     'whitekitten'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}_{file[fileOrder]}.{extension}'
	archive_fmt:  '{id}_{file[id]}'
	root:         'https://whitekitten.art'
}

pub const classes = [
	Class{
		...site
		name:          'WhitekittenTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + r'/?(?:\?([^#]*))?$'
		example:       'https://whitekitten.art/?q=TAG'
		new:           fn () Site {
			return &WhitekittenTag{}
		}
	},
	Class{
		...site
		name:        'WhitekittenPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/posts/(\d+)'
		example:     'https://whitekitten.art/posts/12345'
		new:         fn () Site {
			return &WhitekittenPost{}
		}
	},
]

struct Whitekitten {
	booru.BooruExtractor
mut:
	params Value
}

fn (mut x Whitekitten) init() ! {
	x.params = dict({
		'maxRating': x.config('max-rating', v('explicit'))
	})
}

fn (mut x Whitekitten) post_items(posts fn (Emit) !) ! {
	posts(fn [mut x] (post Value) ! {
		x.prepare_post(post)!
		files := if post.has('files') { post.pop('files') } else { new_list() }
		if files.is_none() {
			return value.new_error('TypeError', "object of type 'NoneType' has no len()")
		}
		post.set('count', files.len())

		x.yield_directory(post)!
		for i, file in files.iter()! {
			post.set('num', i + 1)
			post.set('file', prepare_file(file)!)
			png := file.get('pngUrl')
			post.set('_fallback', if png.truthy() { [png] } else { []Value{} })
			url := file.at('mediaUrl')!.str()
			text.nameext_from_url(url, post)
			x.yield_url(url, post)!
		}
	})!
}

fn (mut x Whitekitten) request_post(post_id string) !Value {
	return x.request_json('${x.root}/api/posts/${post_id}', params: x.params)!.at('data', 'post')!
}

fn (mut x Whitekitten) pagination(params Value, emit Emit) ! {
	url := x.root + '/api/posts'
	params_ := dict({
		'filterMode': v('hidden')
	}).merge(x.params).merge(params)

	for {
		data := x.request_json(url, params: params_)!.at('data')!

		posts := data.get('posts')
		if posts.truthy() {
			for post in posts.iter()! {
				emit(post)!
			}
		}

		cursor := data.get('cursor')
		params_.set('cursor', cursor)
		if !cursor.truthy() {
			break
		}
	}
}

fn (mut x Whitekitten) prepare_post(post Value) ! {
	// post-list endpoint returns summary rows without 'files'/'tags';
	// fetch detail to fill those in
	if !post.has('files') {
		post.update(x.request_post(post.at('id')!.str())!)
	}
	post.set('date', dt.parse_iso(post.at('createdAt')!))
	post.set('date_updated', dt.parse_iso(post.at('updatedAt')!))
	split_tags(post, post.get('tags').or_(new_list()).iter()!)!
}

fn prepare_file(file Value) !Value {
	mut tags := []Value{}
	for key in ['tags', 'inheritedTags', 'impliedTags'] {
		some := file.get(key)
		if some.truthy() {
			tags << some.iter()!
		}
	}

	mut seen := map[string]bool{}
	mut unique := []Value{}
	for tag in tags {
		tid := tag.get('id').hash_key()!
		if tid !in seen {
			seen[tid] = true
			unique << tag
		}
	}

	return split_tags(file, unique)!
}

fn split_tags(obj Value, tags []Value) !Value {
	mut names := []string{}
	mut grouped := map[string][]string{}

	for tag in tags {
		_, _, name := text.rpartition(tag.get('name').or_(v('')).as_str('rpartition')!, ':')
		names << name
		grouped[tag.get('category').or_(v('uncategorized')).str()] << name
	}

	names.sort()
	obj.set('tags', names)
	for cat, tlist in grouped {
		obj.set('tags_' + cat, tlist.sorted())
	}
	return obj
}

// WhitekittenTag extracts whitekitten tag searches.
struct WhitekittenTag {
	Whitekitten
}

fn (mut x WhitekittenTag) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		params := text.parse_query(x.group(0))
		x.kwdict.set('search_tags', params.get_or('q', ''))
		x.pagination(params, emit)!
	})!
}

// WhitekittenPost extracts a single whitekitten post.
struct WhitekittenPost {
	Whitekitten
}

fn (mut x WhitekittenPost) items() ! {
	x.post_items(fn [mut x] (emit Emit) ! {
		emit(x.request_post(x.group(0))!)!
	})!
}
