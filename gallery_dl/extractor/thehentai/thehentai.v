// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://thehentai.net/
module thehentai

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { DateTime, Emit, Value, v }

const base_pattern = r'(?:https?://)?((?:en\.|www\.)?thehentai\.net)'

// site is what the classes have in common.
const site = Class{
	category: 'thehentai'
	root:     'https://thehentai.net'
}

pub const classes = [
	Class{
		...site
		name:          'ThehentaiGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{title}']
		filename_fmt:  '{num:>03}.{extension}'
		archive_fmt:   '{slug}_{num}'
		pattern:       base_pattern + '/(?!tag/|category/)([^/?#]+)'
		example:       'https://thehentai.net/TITLE'
		new:           fn () Site {
			return &ThehentaiGallery{}
		}
	},
	Class{
		...site
		name:        'ThehentaiTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'(/(?:tag|category)/[^/?#]+)(?:/page/(\d+))?'
		example:     'https://thehentai.net/tag/TAG'
		new:         fn () Site {
			return &ThehentaiTag{}
		}
	},
]

struct ThehentaiGallery {
	extractor.GalleryExtractor
mut:
	lang string
}

fn (mut x ThehentaiGallery) setup() ! {
	domain, path := x.group(0), x.group(1)
	x.root = 'https://' + domain
	x.lang = if domain.starts_with('en.') { 'en' } else { 'pt' }
	x.page_url = 'https://${domain}/${path}/'
}

fn (mut x ThehentaiGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x ThehentaiGallery) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	data := value.new_dict()
	data.set('slug', x.group(1))
	data.set('title', text.unescape(after_tag(extr.get('class="post_title', '</'))))
	data.set('cover', x.root + extr.get('<img src="', '"').replace('-300x400.', '.'))
	// these are '' if they are missing
	date := extr.get('class="ico-date"></i><', '</')
	data.set('date', if date != '' { v(x.parse_date(after_tag(date))) } else { v('') })
	updated := extr.get('class="ico-update"></i><', '</')
	data.set('date_updated', if updated != '' { v(x.parse_date(after_tag(updated))) } else { v('') })
	data.set('categories', names(extr.get('class="ico-category"></i></div>', '</div')))
	data.set('tags', names(extr.get('class="ico-tags"></i></div>', '</div>')))
	data.set('artist', text.extr(extr.get('class="ico-artist"></i><', '</div'), '">@', '<'))
	data.set('group', text.extr(extr.get('class="ico-group"></i><', '</div'), '">#', '<'))
	data.set('series', text.extr(extr.get('class="ico-serie"></i><', '</div'), '">#', '<'))
	data.set('parody', names(extr.get('class="ico-parody"></i></div>', '</div')))
	data.set('characters', names(extr.get('class="ico-character"></i></div>', '</div')))
	views := extr.get('class="ico-views"></i><', '</')
	data.set('views', if views != '' { v(text.parse_int(after_tag(views))) } else { v('') })
	data.set('lang', x.lang)
	return data
}

// after_tag is s[s.rfind(">")+1:]
fn after_tag(s string) string {
	return s.all_after_last('>')
}

// names are the texts of the links in `html` without their first character: '#tag'.
fn names(html string) []string {
	return text.split_html(html).map(value.slice(it, 1))
}

const months = [['jan', 'Jan'], ['fev', 'Feb'], ['mar', 'Mar'], ['abr', 'Apr'], ['mai', 'May'],
	['jun', 'Jun'], ['jul', 'Jul'], ['ago', 'Aug'], ['set', 'Sep'], ['out', 'Oct'], ['nov', 'Nov'],
	['dez', 'Dec']]

fn (x &ThehentaiGallery) parse_date(dt_string string) DateTime {
	mut date := dt_string
	if x.lang == 'pt' {
		for month in months {
			if date.contains(month[0]) {
				date = date.replace(month[0], month[1])
				break
			}
		}
	}
	return dt.parse(date, '%d %b %Y')
}

fn (mut x ThehentaiGallery) images(page string, emit Emit) ! {
	html := text.extr(page, 'class="post_imgs', 'class="clearfix')
	for path in text.extract_iter(html, '<img src="', '"') {
		emit(extractor.image(x.root + path.replace('-300x400.', '.')))!
	}
}

struct ThehentaiTag {
	extractor.Extractor
}

fn (mut x ThehentaiTag) items() ! {
	root := 'https://' + x.group(0)
	base := '${root}${x.group(1)}/page/'
	data := v({
		'_extractor': 'ThehentaiGalleryExtractor'
	})
	mut pnum := x.group(2)
	if pnum == '' {
		pnum = '1'
	}

	for {
		page := x.request('${base}${pnum}/')!.text()
		mut extr := text.extract_from(page)

		for extr.get('class="gridPosts', '>') != '' {
			path := text.unescape(extr.get('href="', '"'))
			x.yield_queue(root + path, data)!
		}

		pnum_last := pnum
		pos := page.index('> > </a>') or { -1 }
		href := text.rextr(page, 'href="', '"', pos: pos)
		pnum = text.extr(href, '/page/', '/')
		if pnum == '' || pnum == pnum_last {
			break
		}
	}
}
