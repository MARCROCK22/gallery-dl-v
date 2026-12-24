// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://news.sankakucomplex.com/
module sankakucomplex

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { dict, v }

// site is what the classes have in common.
const site = Class{
	category: 'sankakucomplex'
	root:     'https://news.sankakucomplex.com'
}

pub const classes = [
	Class{
		...site
		name:          'SankakucomplexArticleExtractor'
		subcategory:   'article'
		directory_fmt: ['{category}', '{date:%Y-%m-%d} {title}']
		archive_fmt:   '{date:%Y%m%d}_{filename}'
		pattern:       r'(?:https?://)?(?:news|www)\.sankakucomplex\.com/(\d\d\d\d/\d\d/\d\d/[^/?#]+)'
		example:       'https://news.sankakucomplex.com/1970/01/01/TITLE'
		new:           fn () Site {
			return &SankakucomplexArticle{}
		}
	},
	Class{
		...site
		name:        'SankakucomplexTagExtractor'
		subcategory: 'tag'
		pattern:     r'(?:https?://)?(?:news|www)\.sankakucomplex\.com/((?:tag|category|author)/[^/?#]+)'
		example:     'https://news.sankakucomplex.com/tag/TAG/'
		new:         fn () Site {
			return &SankakucomplexTag{}
		}
	},
]

// SankakucomplexArticle extracts articles on news.sankakucomplex.com.
struct SankakucomplexArticle {
	extractor.Extractor
}

fn (mut x SankakucomplexArticle) items() ! {
	page_url := '${x.root}/${x.group(0)}/?pg=X'
	mut extr := text.extract_from(x.request(page_url)!.text())
	data := dict({
		'title':       v(text.unescape(extr.get('property="og:title" content="', '"')))
		'description': v(text.unescape(extr.get('property="og:description" content="', '"')))
		'date':        v(dt.parse_iso(extr.get('property="article:published_time" content="', '"')))
	})
	content := extr.get('<div class="entry-content">', '</article>')
	mut tags := []string{}
	for i, tag in text.split_html(extr.get('="meta-tags">', '</div>')) {
		if i % 2 == 0 {
			tags << tag
		}
	}
	data.set('tags', tags)

	mut files := extract_images(content)
	if x.config('videos', v(true)).truthy() {
		files << extract_videos(content)
	}
	if x.config('embeds', v(false)).truthy() {
		files << extract_embeds(content)
	}
	data.set('count', files.len)

	x.yield_directory(data)!
	for i, file_url in files {
		mut url := file_url
		file := text.nameext_from_url(url)
		if v(url).idx(0)!.str() == '/' {
			url = text.urljoin(x.root, url)
		}
		file.set('url', url)
		file.set('num', i + 1)
		file.update(data)
		x.yield_url(url, file)!
	}
}

fn extract_images(content string) []string {
	orig := re.re(r'-\d+x\d+\.')
	return util.unique(text.extract_iter(content, 'data-lazy-src="', '"')).map(orig.sub('.', it))
}

fn extract_videos(content string) []string {
	return re.re(r"<source [^>]*src=[\x22']([^\x22']+)").findall(content)
}

fn extract_embeds(content string) []string {
	return re.re(r"<iframe [^>]*src=[\x22']([^\x22']+)").findall(content).map('ytdl:' + it)
}

// SankakucomplexTag extracts sankakucomplex blog articles by tag or author.
struct SankakucomplexTag {
	extractor.Extractor
}

fn (mut x SankakucomplexTag) items() ! {
	mut pnum := 1
	data := dict({
		'_extractor': v('SankakucomplexArticleExtractor')
	})

	for {
		page_url := '${x.root}/${x.group(0)}/page/${pnum}/'
		response := x.request(page_url, fatal: .no)!
		if response.status >= 400 {
			return
		}
		for url in util.unique_sequence(text.extract_iter(response.text(), 'data-direct="', '"')) {
			x.yield_queue(url, data)!
		}
		pnum++
	}
}
