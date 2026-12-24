// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://vanilla-rock.com/
module vanillarock

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { v }

// site is what the classes have in common.
const site = Class{
	category: 'vanillarock'
	root:     'https://vanilla-rock.com'
}

pub const classes = [
	Class{
		...site
		name:          'VanillarockPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{path}']
		filename_fmt:  '{num:>02}.{extension}'
		archive_fmt:   '{filename}'
		pattern:       r'(?:https?://)?(?:www\.)?vanilla-rock\.com(/(?!category/|tag/)[^/?#]+)/?$'
		example:       'https://vanilla-rock.com/TITLE'
		new:           fn () Site {
			return &VanillarockPost{}
		}
	},
	Class{
		...site
		name:        'VanillarockTagExtractor'
		subcategory: 'tag'
		pattern:     r'(?:https?://)?(?:www\.)?vanilla-rock\.com(/(?:tag|category)/[^?#]+)'
		example:     'https://vanilla-rock.com/tag/TAG'
		new:         fn () Site {
			return &VanillarockTag{}
		}
	},
]

// Vanillarock is the base of the vanillarock extractors.
struct Vanillarock {
	extractor.Extractor
mut:
	path string
}

fn (mut x Vanillarock) setup() ! {
	x.path = x.group(0)
}

// VanillarockPost is for blogposts on vanilla-rock.com.
struct VanillarockPost {
	Vanillarock
}

fn (mut x VanillarockPost) items() ! {
	mut extr := text.extract_from(x.request(x.root + x.path)!.text())
	name := extr.get('<h1 class="entry-title">', '<')

	mut imgs := []string{}
	for {
		img := extr.get('<div class="main-img">', '</div>')
		if img == '' {
			break
		}
		imgs << text.extr(img, 'href="', '"')
	}

	date := extr.get('<div class="date">', '</div>')
	mut tags := []string{}
	for i, tag in text.split_html(extr.get('<div class="cat-tag">', '</div>')) {
		if i % 2 == 0 {
			tags << tag
		}
	}
	data := value.dict({
		'count': v(imgs.len)
		'title': v(text.unescape(name))
		'path':  v(x.path.trim('/'))
		'date':  v(dt.parse_iso(date))
		'tags':  v(tags)
	})

	x.yield_directory(data)!
	for i, url in imgs {
		data.set('num', i + 1)
		x.yield_url(url, text.nameext_from_url(url, data))!
	}
}

// VanillarockTag is for vanillarock blog posts by tag or category.
struct VanillarockTag {
	Vanillarock
}

fn (mut x VanillarockTag) items() ! {
	mut url := x.root + x.path
	data := v({
		'_extractor': 'VanillarockPostExtractor'
	})

	for url != '' {
		mut extr := text.extract_from(x.request(url)!.text())
		for {
			post := extr.get('<h2 class="entry-title">', '</h2>')
			if post == '' {
				break
			}
			x.yield_queue(text.extr(post, 'href="', '"'), data)!
		}
		url = text.unescape(extr.get('class="next page-numbers" href="', '"'))
	}
}
