// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://h.mg-renders.net/ and https://a.mg-renders.net/
module mgrenders

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.blogger
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { dict, new_dict, v }

const base_pattern = r'(?:https?://)?([ah])\.mg\-renders\.net'

// site is what the classes have in common.
const site = Class{
	category:       'mgrenders'
	root:           'https://a.mg-renders.net'
	cookies_domain: '.mg-renders.net'
}

pub const classes = [
	Class{
		...site
		name:         'MgrendersPostExtractor'
		subcategory:  'post'
		filename_fmt: '{date:%Y-%m-%d} {title}.{extension}'
		archive_fmt:  '{post_url}'
		pattern:      base_pattern + r'(/\d{4}/\d{2}/[\w-]+)'
		example:      'https://a.mg-renders.net/2020/12/SLUG-12345.html'
		new:          fn () Site {
			return &MgrendersPost{}
		}
	},
	Class{
		...site
		name:        'MgrendersSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + '/search/label/([^/?#]+)'
		example:     'https://a.mg-renders.net/search/label/LABEL'
		new:         fn () Site {
			return &MgrendersSearch{}
		}
	},
]

struct Mgrenders {
	extractor.Extractor
}

fn (mut x Mgrenders) init() ! {
	x.root = 'https://${x.group(0)}.mg-renders.net'
}

struct MgrendersPost {
	Mgrenders
}

const title_pattern = r'(?i)(?:(.+) - )?(.+) Render(?: (?:.*\[(.+)\])?(?:.*#(\d+))?)?'

fn (mut x MgrendersPost) items() ! {
	post_url := '${x.root}${x.group(1)}.html'
	page := x.request(post_url)!.text()
	mut extr := text.extract_from(page)

	post := new_dict()
	title := text.unescape(extr.get("<meta content='", "'"))
	post.set('title', title)
	post.set('date', dt.parse_iso(extr.get("class='published' title='", "'")))
	file_url := text.unescape(text.extr(extr.get("id='download-o'", '</div>'), "href='", "'"))
	post.set('url', file_url)
	post.set('tags', text.split_html(extr.get("id='post-labels'", '</span>'))#[1..])
	post.set('post_url', post_url)

	if m := re.re(title_pattern).match_(title) {
		for i, key in ['series', 'character', 'artist', 'id'] {
			post.set(key, if m.has(i + 1) { v(m.group(i + 1)) } else { value.none_ })
		}
	}

	url := blogger.original(text.ensure_http_scheme(file_url))
	text.nameext_from_url(url, post)
	x.yield_directory(post)!
	x.yield_url(url, post)!
}

struct MgrendersSearch {
	Mgrenders
}

fn (mut x MgrendersSearch) items() ! {
	mut url := '${x.root}/search/label/${x.group(1)}?&max-results=48'
	data := dict({
		'_extractor': v('MgrendersPostExtractor')
	})
	urls := re.re(r"<a class='m?title' href='([^']+)")
	for {
		page := x.request(url)!.text()

		for post_url in urls.findall(page) {
			x.yield_queue(text.unescape(post_url), data)!
		}

		pos := page.index('>Next &#187;<') or { break }
		url = text.unescape(text.rextr(page, "href='", "'", pos: pos))
	}
}
