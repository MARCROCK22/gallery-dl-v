// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://nekohouse.su/
module nekohouse

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?nekohouse\.su'

// site is what the classes have in common.
const site = Class{
	category: 'nekohouse'
	root:     'https://nekohouse.su'
}

pub const classes = [
	Class{
		...site
		name:          'NekohousePostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{service}', '{username} ({user_id})',
			'{post_id} {date} {title[b:230]}']
		filename_fmt:  '{num:>02} {id|filename}.{extension}'
		archive_fmt:   '{service}_{user_id}_{post_id}_{hash}'
		pattern:       base_pattern + '/([^/?#]+)/user/([^/?#]+)/post/([^/?#]+)'
		example:       'https://nekohouse.su/SERVICE/user/12345/post/12345'
		new:           fn () Site {
			return &Post{}
		}
	},
	Class{
		...site
		name:        'NekohouseUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/([^/?#]+)/user/([^/?#]+)/?(?:\?([^#]+))?(?:$|\?|#)'
		example:     'https://nekohouse.su/SERVICE/user/12345'
		new:         fn () Site {
			return &User{}
		}
	},
]

struct Post {
	extractor.Extractor
}

fn (mut x Post) items() ! {
	service, user_id, post_id := x.group(0), x.group(1), x.group(2)
	html := x.request('${x.root}/${service}/user/${user_id}/post/${post_id}')!.text()

	files := x.extract_files(html)
	post := x.extract_post(html)
	post.set('service', service)
	post.set('user_id', user_id)
	post.set('post_id', post_id)
	post.set('count', files.len)

	x.yield_directory(post)!
	for i, file in files {
		post.set('num', i + 1)
		url := file.at('url')!.str()
		text.nameext_from_url(url, file)
		file.set('hash', file.at('filename')!)
		file.update(post)
		if file.has('name') {
			text.nameext_from_url(file.pop('name').str(), file)
		}
		x.yield_url(url, file)!
	}
}

fn (x &Post) extract_post(html string) Value {
	mut extr := text.extract_from(html)
	_, _, username := text.rpartition(extr.get('class="scrape__user-name', '</'), '>')
	_, _, title := text.rpartition(extr.get('class="scrape__title', '</'), '>')
	return value.dict({
		'username': v(text.unescape(text.strip(username)))
		'title':    v(text.unescape(title))
		'date':     v(dt.parse_iso(value.slice(extr.get('datetime="', '"'), 0, 19)))
		'content':  v(text.unescape(text.strip(extr.get('class="scrape__content">', '</div>'))))
	})
}

fn (x &Post) extract_files(html string) []Value {
	mut files := []Value{}

	mut extr := text.extract_from(text.extr(html, 'class="scrape__files"', '<footer'))
	for {
		file_id := extr.get('<a href="/post/', '"')
		if file_id == '' {
			break
		}
		files << value.dict({
			'id':   v(file_id)
			'url':  v(x.root + extr.get('href="', '"'))
			'type': v('file')
		})
	}

	extr = text.extract_from(text.extr(html, 'class="scrape__attachments"', '</ul>'))
	for {
		url := extr.get('href="', '"')
		if url == '' {
			break
		}
		files << value.dict({
			'id':   v('')
			'url':  v(x.root + url)
			'name': v(text.unescape(extr.get('download="', '"')))
			'type': v('attachment')
		})
	}

	return files
}

struct User {
	extractor.Extractor
}

fn (mut x User) items() ! {
	creator_url := '${x.root}/${x.group(0)}/user/${x.group(1)}'
	mut offset := 0

	data := value.dict({
		'_extractor': v('NekohousePostExtractor')
	})
	for {
		html := x.request(creator_url,
			params: value.dict({
				'o': v(offset)
			})
		)!.text()

		posts := text.extract_iter(html, '<article', '</article>')
		for post in posts {
			x.yield_queue(x.root + text.extr(post, '<a href="', '"'), data)!
		}

		if posts.len < 50 {
			return
		}
		offset += 50
	}
}
