// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hatenablog.com
module hatenablog

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.re
import gallery_dl.text
import gallery_dl.value { Value, new_dict, v }

const base_pattern = r'(?:hatenablog:https?://([^/?#]+)|(?:https?://)?([\w-]+\.(?:hatenablog\.(?:com|jp)|hatenadiary\.com|hateblo\.jp)))'

// site is what the classes have in common.
const site = Class{
	category:      'hatenablog'
	directory_fmt: ['{category}', '{domain}']
	filename_fmt:  '{category}_{domain}_{entry}_{num:>02}.{extension}'
	archive_fmt:   '{filename}'
}

pub const classes = [
	Class{
		...site
		name:        'HatenablogEntryExtractor'
		subcategory: 'entry'
		pattern:     base_pattern + r'/entry/([^?#]+)(?:\?([^#]*))?(?:#.*)?$'
		example:     'https://BLOG.hatenablog.com/entry/PATH'
		new:         fn () Site {
			return &HatenablogEntry{}
		}
	},
	Class{
		...site
		name:        'HatenablogHomeExtractor'
		subcategory: 'home'
		pattern:     base_pattern + r'(/?)(?:\?([^#]*))?(?:#.*)?$'
		example:     'https://BLOG.hatenablog.com'
		new:         fn () Site {
			return &HatenablogEntries{}
		}
	},
	Class{
		...site
		name:        'HatenablogArchiveExtractor'
		subcategory: 'archive'
		pattern:     base_pattern + r'(/archive(?:/\d+(?:/\d+(?:/\d+)?)?|/category/[^?#]+)?)(?:\?([^#]*))?(?:#.*)?$'
		example:     'https://BLOG.hatenablog.com/archive/2024'
		new:         fn () Site {
			return &HatenablogEntries{}
		}
	},
	Class{
		...site
		name:        'HatenablogSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'(/search)(?:\?([^#]*))?(?:#.*)?$'
		example:     'https://BLOG.hatenablog.com/search?q=QUERY'
		new:         fn () Site {
			return &HatenablogEntries{ allowed_parameters: ['q'] }
		}
	},
]

// Hatenablog is the base of the HatenaBlog extractors.
struct Hatenablog {
	extractor.Extractor
mut:
	domain string
}

fn (mut x Hatenablog) setup() ! {
	x.domain = if x.group(0) != '' { x.group(0) } else { x.group(1) }
}

fn (mut x Hatenablog) handle_article(article string) ! {
	mut extr := text.extract_from(article)
	date := dt.parse_iso(extr.get('<time datetime="', '"'))
	entry_link := text.unescape(extr.get('<a href="', '"'))
	_, _, entry := text.partition(entry_link, '/entry/')
	title := text.unescape(extr.get('>', '<'))
	content := extr.get('<div class="entry-content hatenablog-entry">', '</div>')

	mut images := []string{}
	for m in re.re(r'<img +([^>]+)').finditer(content) {
		attributes := m.group(1)
		if !attributes.contains('class="hatena-fotolife"') {
			continue
		}
		image := text.unescape(text.extr(attributes, 'src="', '"'))
		images << image
	}

	data := value.dict({
		'domain': v(x.domain)
		'date':   v(date)
		'entry':  v(entry)
		'title':  v(title)
		'count':  v(images.len)
	})
	x.yield_directory(data)!
	for i, url in images {
		data.set('num', i + 1)
		x.yield_url(url, text.nameext_from_url(url, data))!
	}
}

// HatenablogEntries is the base for a list of entries.
struct HatenablogEntries {
	Hatenablog
	allowed_parameters []string
mut:
	path  string
	query Value
}

fn (mut x HatenablogEntries) setup() ! {
	x.Hatenablog.setup()!
	x.path = x.group(2)
	x.query = new_dict()
	for key, val in text.parse_query(x.group(3)).items() {
		if x.acceptable_query(key) {
			x.query.set(key, val)
		}
	}
}

fn (mut x HatenablogEntries) items() ! {
	mut url := 'https://' + x.domain + x.path
	mut query := x.query

	for url != '' {
		page := x.request(url, params: query)!.text()

		mut extr := text.extract_from(page)
		attributes := extr.get('<body ', '>')
		if attributes.contains('page-archive') {
			x.handle_partial_articles(mut extr)!
		} else {
			x.handle_full_articles(mut extr)!
		}

		url = if m := re.re(r' class="pager-next">\s*<a href="([^"]+)').search(page) {
			text.unescape(m.group(1))
		} else {
			''
		}
		query = value.none_
	}
}

fn (mut x HatenablogEntries) handle_partial_articles(mut extr text.ExtractFrom) ! {
	for {
		section := extr.get('<section class="archive-entry', '</section>')
		if section == '' {
			break
		}

		url := 'hatenablog:' +
			text.unescape(text.extr(section, '<a class="entry-title-link" href="', '"'))
		data := v({
			'_extractor': 'HatenablogEntryExtractor'
		})
		x.yield_queue(url, data)!
	}
}

fn (mut x HatenablogEntries) handle_full_articles(mut extr text.ExtractFrom) ! {
	for {
		attributes := extr.get('<article ', '>')
		if attributes == '' {
			break
		}
		if attributes.contains('no-entry') {
			continue
		}

		article := extr.get('', '</article>')
		x.handle_article(article)!
	}
}

fn (x &HatenablogEntries) acceptable_query(key string) bool {
	return key == 'page' || key in x.allowed_parameters
}

struct HatenablogEntry {
	Hatenablog
mut:
	path string
}

fn (mut x HatenablogEntry) setup() ! {
	x.Hatenablog.setup()!
	x.path = x.group(2)
}

fn (mut x HatenablogEntry) items() ! {
	url := 'https://' + x.domain + '/entry/' + x.path
	page := x.request(url)!.text()

	mut extr := text.extract_from(page)
	for {
		attributes := extr.get('<article ', '>')
		if attributes.contains('no-entry') {
			continue
		}
		article := extr.get('', '</article>')
		x.handle_article(article)!
		return
	}
}
