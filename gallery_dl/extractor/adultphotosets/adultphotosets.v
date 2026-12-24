// Copyright 2026 w43322
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://adultphotosets.best/
module adultphotosets

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, v }

const base_pattern = r'(?:https?://)?(?:www\.)?adultphotosets\.best'

// site is what the classes have in common.
const site = Class{
	category:         'adultphotosets'
	root:             'https://adultphotosets.best'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'AdultphotosetsGalleryExtractor'
		subcategory:   'gallery'
		parent:        true
		directory_fmt: ['{category}', '{title} ({gallery_id})']
		pattern:       base_pattern + r'/(?:(amateur-photo|hentai-pictures|(?:alternative|artistic|softcore|hardcore|lesbian)-photo-sets)/)?(\d+)-([^/?#]+)\.html'
		example:       'https://adultphotosets.best/hardcore-photo-sets/123-TITLE.html'
		new:           fn () Site {
			return &Gallery{}
		}
	},
	Class{
		...site
		name:        'AdultphotosetsTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'(/tags/([^/?#]+)(?:/page/\d+)?)'
		example:     'https://adultphotosets.best/tags/TAG/'
		new:         fn () Site {
			return &Tag{}
		}
	},
	Class{
		...site
		name:        'AdultphotosetsCategoryExtractor'
		subcategory: 'category'
		pattern:     base_pattern + r'(/(amateur-photo|hentai-pictures|(?:alternative|artistic|softcore|hardcore|lesbian)-photo-sets)(?:/page/\d+)?)/?$'
		example:     'https://adultphotosets.best/softcore-photo-sets/'
		new:         fn () Site {
			return &Category{}
		}
	},
	Class{
		...site
		name:        'AdultphotosetsHomeExtractor'
		subcategory: 'home'
		pattern:     base_pattern + r'(/page/\d+)?/?$'
		example:     'https://adultphotosets.best/'
		new:         fn () Site {
			return &Home{}
		}
	},
]

// Adultphotosets is the base of the adultphotosets extractors.
struct Adultphotosets {
	extractor.Extractor
}

// queue_galleries is AdultphotosetsExtractor.items(), with what galleries() returns:
// self._pagination(url).
fn (mut x Adultphotosets) queue_galleries(first string) ! {
	data := value.dict({
		'_extractor': v('AdultphotosetsGalleryExtractor')
	})
	cls := extractor.class_named('AdultphotosetsGalleryExtractor') or { return }
	pattern := re.re(cls.pattern)
	mut url := first
	mut last := ''

	for {
		page := x.request(url)!.text()

		for m in pattern.finditer(page) {
			if m.group(0) != last {
				last = m.group(0)
				x.yield_queue(last, data)!
			}
		}

		nav := text.extr(page, '<span class="page_next"', '</span>')
		url = text.extr(nav, '<a href="', '"')
		if url == '' {
			break
		}
		url = text.unescape(url)
	}
}

// Gallery is for adultphotosets image galleries
struct Gallery {
	Adultphotosets
}

fn (mut x Gallery) items() ! {
	page := x.request(x.url)!.text()
	article := text.extr(page, '<article', '</article>')
	images := x.images(article)
	data := x.metadata(page, article)
	data.set('count', images.len)

	x.yield_directory(data)!
	for i, url in images {
		data.set('num', i + 1)
		x.yield_queue(text.unescape(url), data)!
	}
}

fn (x &Gallery) metadata(page string, article string) Value {
	_, _, likes := text.rpartition(text.extr(article, '<span id="ratig-layer-', '</'), '>')
	return value.dict({
		'gallery_id': v(text.parse_int(x.group(1)))
		'slug':       v(x.group(2))
		'section':    v(x.group(0))
		'title':      v(text.strip(text.unescape(text.extr(article, '<h2 class="title">', '</h2>'))))
		'date':       v(dt.parse_iso(text.extr(article, '<time datetime="', '"')))
		'uploader':   v(text.unescape(text.extr(article, 'onclick="ShowProfile(\'', "'")))
		'tags':       v(text.split_html(text.extr(page, '<div class="tag_list">', '</div>')))
		'likes':      v(text.parse_int(likes))
		'views':      v(text.parse_int(text.extr(article, 'title="Views: ', '"')))
		'comments':   v(text.parse_int(text.extr(article, 'title="Comments: ', '"')))
	})
}

fn (x &Gallery) images(article string) []string {
	content := text.extr(article, '<!--QuoteEEnd--><br><br>', '\n')
	if content != '' {
		return text.extract_iter(content, ' href="', '"')
	}

	// legacy galleries
	legacy := text.extr(article, '<div class="text">', '<div class="story_tools')
	return text.extract_iter(legacy, ' href="', '"').filter(!it.starts_with(x.root))
}

// Tag is for adultphotosets tag searches
struct Tag {
	Adultphotosets
}

fn (mut x Tag) items() ! {
	x.kwdict.set('search_tags', text.unquote(x.group(1)))
	x.queue_galleries('${x.root}${x.group(0)}/')!
}

// Category is for adultphotosets image categories
struct Category {
	Adultphotosets
}

fn (mut x Category) items() ! {
	x.kwdict.set('section', x.group(1))
	x.queue_galleries('${x.root}${x.group(0)}/')!
}

// Home is for the adultphotosets home listing
struct Home {
	Adultphotosets
}

fn (mut x Home) items() ! {
	x.queue_galleries('${x.root}${x.group(0)}/')!
}
