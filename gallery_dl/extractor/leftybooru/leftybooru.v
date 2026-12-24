// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://lefty.pictures/
module leftybooru

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

const base_pattern = r'(?:https?://)?lefty\.pictures'

// site is what the classes have in common.
const site = Class{
	category:     'leftybooru'
	basecategory: 'shimmie2'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	archive_fmt:  '{id}'
	root:         'https://lefty.pictures'
}

pub const classes = [
	Class{
		...site
		name:        'LeftybooruPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/post/view/(\d+)'
		example:     'https://lefty.pictures/post/view/12345'
		new:         fn () Site {
			return &LeftybooruPost{}
		}
	},
	Class{
		...site
		name:          'LeftybooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + r'/post/list/(?:([^/?#]+)/)?(\d+)'
		example:       'https://lefty.pictures/post/list/TAG/1'
		new:           fn () Site {
			return &LeftybooruTag{}
		}
	},
]

struct Leftybooru {
	booru.BooruExtractor
}

fn (mut x Leftybooru) init() ! {
	x.page_start = 1
	x.per_page = 24
}

fn (mut x Leftybooru) prepare(post Value) ! {
	for key in ['id', 'width', 'height'] {
		post.set(key, text.parse_int(post.at(key)!))
	}
}

struct LeftybooruPost {
	Leftybooru
}

fn (mut x LeftybooruPost) items() ! {
	booru.items(mut x)!
}

fn (mut x LeftybooruPost) posts(emit Emit) ! {
	post_id := x.group(0)
	url := '${x.root}/post/view/${post_id}'
	mut extr := text.extract_from(x.request(url)!.text())

	post := new_dict()
	post.set('id', post_id)
	post.set('tags', text.unescape(extr.get("name='keywords' content='", "'")).split(', '))
	post.set('file_url', extr.get("property='og:image' content='", "'"))
	post.set('width', extr.get("property='og:image:width' content='", "'"))
	post.set('height', extr.get("property='og:image:height' content='", "'"))
	post.set('md5', extr.get('/_images/', '/'))
	post.set('uploader', extr.get(">Uploader: <a href='/user/", "'"))
	post.set('date', dt.parse_iso(extr.get("datetime='", "'")))
	post.set('size', text.parse_bytes(extr.get('>Size: ', 'B')))
	post.set('type', extr.get('>Type: ', '<'))
	post.set('duration', extr.get('>Length: ', '<'))
	post.set('rating', text.lower(value.slice(extr.get('>Rating: ', '</'), 34, 35)))
	post.set('score', extr.get('>Post Score: ', '<'))
	source := text.remove_html(extr.get(">Source</a></th><td><span class='view'><div>", '</'))
	post.set('source', if source == 'Unknown' { value.none_ } else { v(source) })
	parent_id := extr.get(">Parent</th><td><span class='view'>", '<')
	post.set('parent_id', if parent_id == 'None' { value.none_ } else { v(parent_id) })

	emit(post)!
}

struct LeftybooruTag {
	Leftybooru
}

fn (mut x LeftybooruTag) items() ! {
	booru.items(mut x)!
}

fn (mut x LeftybooruTag) posts(emit Emit) ! {
	tags := x.group(0)
	mut pnum := text.parse_int(x.group(1), 1) + x.page_start - 1
	x.kwdict.set('search_tags', text.unquote(tags))

	base := x.root + '/_images/'
	for {
		page := x.request('${x.root}/post/list/${tags}/${pnum}')!.text()
		mut extr := text.extract_from(page)

		for {
			pid := extr.get("<a href='/post/view/", "'")
			if pid == '' {
				break
			}

			post := new_dict()
			post.set('id', pid)
			post_tags := text.unescape(extr.get("data-tags='", "'"))
			post.set('tags', post_tags.split(' '))
			mime := extr.get("data-mime='", "'")
			post.set('type', mime)
			post.set('rating', extr.get("data-rating='", "'"))
			post.set('width', extr.get(' // ', 'x'))
			post.set('height', extr.get('', ' '))
			post.set('size', text.parse_bytes(extr.get('// ', 'B')))
			md5 := extr.get('/_thumbs/', '/')
			post.set('md5', md5)

			_, _, ext := text.rpartition(mime, '/')
			post.set('file_url', '${base}${md5}/${pid} - ${post_tags}.${ext}')

			emit(post)!
		}

		if !page.contains("id='nextlink'") {
			break
		}
		pnum++
	}
}
