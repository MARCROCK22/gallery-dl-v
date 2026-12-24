// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://coomerfans.com/
module coomerfans

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { new_dict, v }

const base_pattern = r'(?:https?://)?(?:www\.)?coomerfans\.com'

// site is what the classes have in common.
const site = Class{
	category:      'coomerfans'
	directory_fmt: ['{category}', '{service}', '{username} ({user})']
	filename_fmt:  '{id}_{num}.{extension}'
	archive_fmt:   '{service}_{user}_{id}_{num}'
	root:          'https://coomerfans.com'
}

pub const classes = [
	Class{
		...site
		name:        'CoomerfansPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/p/(\d+)/(\d+)/(\w+)'
		example:     'https://coomerfans.com/p/12345/67890/SERVICE'
		new:         fn () Site {
			return &CoomerfansPost{}
		}
	},
	Class{
		...site
		name:        'CoomerfansCreatorExtractor'
		subcategory: 'creator'
		pattern:     base_pattern + r'/u/(\w+)/(\d+)/([^/?#]+)(?:\?page=(\d+))?'
		example:     'https://coomerfans.com/u/onlyfans/12345/USERNAME'
		new:         fn () Site {
			return &CoomerfansCreator{}
		}
	},
]

// CoomerfansPost is for individual posts on coomerfans.com
struct CoomerfansPost {
	extractor.Extractor
}

fn (mut x CoomerfansPost) items() ! {
	post_id, creator_id, service := x.group(0), x.group(1), x.group(2)
	post_url := '${x.root}/p/${post_id}/${creator_id}/${service}'
	page := x.request(post_url)!.text()
	mut extr := text.extract_from(page)

	post := new_dict()
	post.set('id', text.parse_int(post_id))
	post.set('user', text.parse_int(creator_id))
	post.set('service', service)
	post.set('username', text.unescape(extr.get('class="model-name">', '<')))
	post.set('title', text.unescape(extr.get('<h1>', '<')))
	post.set('date', dt.parse_iso(extr.get('class="post-date">Added ', ' &#43;')))
	post.set('content', extr.get('<p>', '</p>'))
	post.set('post_url', post_url)
	post.set('_http_headers', v({
		'Referer': post_url
	}))

	body := extr.get('class="post-body"', '\n                </div>')
	files := new_dict()
	for groups in re.re(r'<(?:img|sourc(e)) src="([^"]+)').findall_groups(body) {
		url := text.unescape(groups[1])
		file := text.nameext_from_url(url)
		hash := file.get('filename').str()
		if files.has(hash) {
			continue
		}
		file.set('hash', hash)
		file.set('type', if groups[0] != '' { 'video' } else { 'image' })
		file.set('url', url)
		files.set(hash, file)
	}

	post.set('count', files.len())
	x.yield_directory(post)!
	for i, file in files.values() {
		post.set('num', i + 1)
		post.update(file)
		x.yield_url(file.get('url').str(), post)!
	}
}

// CoomerfansCreator is for all posts from a coomerfans creator
struct CoomerfansCreator {
	extractor.Extractor
}

fn (mut x CoomerfansCreator) items() ! {
	service, creator_id, username := x.group(0), x.group(1), x.group(2)
	url := '${x.root}/u/${service}/${creator_id}/${username}'
	data := v({
		'_extractor': 'CoomerfansPostExtractor'
	})

	mut num := text.parse_int(x.group(3), 1)
	for {
		page := x.request(url,
			params: value.dict({
				'page': v(num)
			})
		)!.text()

		paths := text.extract_iter(page, '<h3><a href="', '"')
		for path in paths {
			x.yield_queue(x.root + path, data)!
		}

		if paths.len == 0 || !page.contains('>Next</a>') {
			break
		}
		num++
	}
}
