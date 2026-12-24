// Copyright 2021-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://rule34.us/
module rule34us

import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

// site is what the classes have in common.
const site = Class{
	category:     'rule34us'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	root:         'https://rule34.us'
}

pub const classes = [
	Class{
		...site
		name:          'Rule34usTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'(?:https?://)?rule34\.us/index\.php\?r=posts/index&q=([^&#]*)'
		example:       'https://rule34.us/index.php?r=posts/index&q=TAG'
		new:           fn () Site {
			return &Rule34usTag{}
		}
	},
	Class{
		...site
		name:        'Rule34usPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     r'(?:https?://)?rule34\.us/index\.php\?r=posts/view&id=(\d+)'
		example:     'https://rule34.us/index.php?r=posts/view&id=12345'
		new:         fn () Site {
			return &Rule34usPost{}
		}
	},
]

struct Rule34us {
	booru.BooruExtractor
}

fn (mut x Rule34us) init() ! {
	x.per_page = 42
}

fn (mut x Rule34us) parse_post(post_id string) !Value {
	page := x.request('${x.root}/index.php?r=posts/view&id=${post_id}')!.text()
	mut extr := text.extract_from(page)

	post := new_dict()
	post.set('id', post_id)
	post.set('tags', text.unescape(extr.get('name="keywords" content="', '"').trim_right(', ')))
	post.set('uploader', text.extract_value(extr.get('Added by: ', '</li>'), '>', '<'))
	post.set('score', text.extract_value(extr.get('Score: ', '> - <'), '>', '<'))
	post.set('width', extr.get('Size: ', 'w'))
	post.set('height', extr.get(' x ', 'h'))
	mut url := extr.get('<source src="', '"')
	if url == '' {
		url = extr.get('<img src="', '"')
	}
	post.set('file_url', url)

	if url.contains('//video-cdn1.') {
		post.set('file_url', url.replace('//video-cdn1.', '//video.'))
		post.set('_fallback', [url])
	}
	slash, dot := url.last_index('/') or { -1 }, url.last_index('.') or { -1 }
	post.set('md5', value.slice(url, slash + 1, dot))

	mut tags := map[string][]string{}
	for tag in re.re(r'<li class="([^-"]+)-tag"[^>]*><a href="[^;"]+;q=([^"]+)').findall_groups(page) {
		tags[tag[0]] << text.unquote(tag[1])
	}
	for key, val in tags {
		post.set('tags_' + key, val.join(' '))
	}

	return post
}

struct Rule34usTag {
	Rule34us
}

fn (mut x Rule34usTag) items() ! {
	booru.items(mut x)!
}

fn (mut x Rule34usTag) posts(emit Emit) ! {
	tags := text.unquote(x.group(0).replace('+', ' '))
	x.kwdict.set('search_tags', tags)
	tags_or := tags.contains(' ~ ')

	url := x.root + '/index.php'
	mut pnum := x.page_start
	params := value.dict({
		'r':    v('posts/index')
		'q':    v(tags)
		'page': v(pnum)
	})

	for {
		page := x.request(url, params: params)!.text()

		ids := text.extract_iter(page, '><a id="', '"')
		for post_id in ids {
			emit(x.parse_post(post_id)!)!
		}

		if ids.len < x.per_page {
			break
		}

		if tags_or {
			// Workaround for OR searches
			// https://codeberg.org/mikf/gallery-dl/pulls/658
			pnum++
			params.set('page', pnum)
		} else {
			params.set('q', '${tags} id:<${ids.last()}')
			params.delete('page')
		}
	}
}

struct Rule34usPost {
	Rule34us
}

fn (mut x Rule34usPost) items() ! {
	booru.items(mut x)!
}

fn (mut x Rule34usPost) posts(emit Emit) ! {
	emit(x.parse_post(x.group(0))!)!
}
