// Copyright 2025-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://imhentai.xxx/ and mirror sites
module imhentai

import gallery_dl.extractor { Class, Instance, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, v }

const family = extractor.new_family('IMHentai', [
	Instance{
		category: 'imhentai'
		root:     'https://imhentai.xxx'
		pattern:  r'(?:www\.)?imhentai\.xxx'
	},
	Instance{
		category: 'hentaiera'
		root:     'https://hentaiera.com'
		pattern:  r'(?:www\.)?hentaiera\.com'
	},
	Instance{
		category: 'hentairox'
		root:     'https://hentairox.com'
		pattern:  r'(?:www\.)?hentairox\.com'
	},
	Instance{
		category: 'hentaifox'
		root:     'https://hentaifox.com'
		pattern:  r'(?:www\.)?hentaifox\.com'
	},
	Instance{
		category: 'hentaienvy'
		root:     'https://hentaienvy.com'
		pattern:  r'(?:www\.)?hentaienvy\.com'
	},
	Instance{
		category: 'hentaizap'
		root:     'https://hentaizap.com'
		pattern:  r'(?:www\.)?hentaizap\.com'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory: 'IMHentai'
	family:       family
}

pub const classes = [
	Class{
		...extractor.gallery_class
		name:         'ImhentaiGalleryExtractor'
		basecategory: 'IMHentai'
		family:       family
		pattern:      r'/(?:gallery|view)/(\d+)'
		example:      'https://imhentai.xxx/gallery/12345/'
		new:          fn () Site {
			return &ImhentaiGallery{}
		}
	},
	Class{
		...site
		name:        'ImhentaiTagExtractor'
		subcategory: 'tag'
		pattern:     '(/(?:artist|category|character|group|language|parody|tag)/([^/?#]+))'
		example:     'https://imhentai.xxx/tag/TAG/'
		new:         fn () Site {
			return &ImhentaiTag{}
		}
	},
	Class{
		...site
		name:        'ImhentaiSearchExtractor'
		subcategory: 'search'
		pattern:     r'(/(?:advanced-)?search/?\?[^#]+|/[^/?#]+/?)'
		example:     'https://imhentai.xxx/search/?key=QUERY'
		new:         fn () Site {
			return &ImhentaiSearch{}
		}
	},
]

struct Imhentai {
	extractor.Extractor
}

fn (mut x Imhentai) pagination(first_url string) ! {
	mut url := first_url
	mut prev := ''
	base := x.root + '/gallery/'
	data := v({
		'_extractor': 'ImhentaiGalleryExtractor'
	})

	for {
		mut page := x.request(url)!.text()
		if pos := page.index('class="ranking_list"') {
			page = page[..pos]
		} else if pos := page.index('-home-ranking') {
			page = page[..pos]
		}

		mut extr := text.extract_from(page)

		for {
			gallery_id := extr.get('href="/gallery/', '"')
			if gallery_id == '' {
				break
			}
			if gallery_id == prev {
				continue
			}
			x.yield_queue(base + gallery_id, data)!
			prev = gallery_id
		}

		mut href := text.rextr(page, "class='page-link' href='", "'")
		if href == '' {
			next := text.iextr(page, 'rel="next"', '<', '>')
			if next != '' {
				href = text.unescape(text.extr(next, 'href="', '"'))
			}
		}
		if href == '' || href == '#' {
			return
		}
		if href[0] == `/` {
			if href.len < 2 {
				return value.new_error('IndexError', 'string index out of range')
			}
			href = if href[1] == `/` { 'https:' + href } else { x.root + href }
		}
		url = href
	}
}

struct ImhentaiGallery {
	extractor.GalleryExtractor
mut:
	gallery_id string
	pages      string // JSON; '' when it is in the reader's page only
}

fn (mut x ImhentaiGallery) setup() ! {
	x.gallery_id = x.group(-1)
	x.page_url = '${x.root}/gallery/${x.gallery_id}/'
}

fn (mut x ImhentaiGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x ImhentaiGallery) metadata(page string) !Value {
	mut extr := text.extract_from(page)

	title := extr.get('<h1', '<')
	mut title_alt, mut end := '', ''
	x.pages = text.extr(page, "\$.parseJSON('", "'")
	if x.pages != '' {
		title_alt = extr.get('class="subtitle">', '<')
		end = if extr.get('<ul class="galleries_info', '>') != '' { '</li' } else { '</ul' }
	} else {
		title_alt = extr.get('-gallery-description">', '<')
		end = '</div'
	}

	data := value.new_dict()
	data.set('gallery_id', text.parse_int(x.gallery_id))
	data.set('title', text.unescape(title[(title.index('>') or { -1 }) + 1..]))
	data.set('title_alt', text.unescape(title_alt))
	data.set('parody', split(extr.get('>Parodies', end)))
	data.set('character', split(extr.get('>Characters', end)))
	data.set('tags', split(extr.get('>Tags', end)))
	data.set('artist', split(extr.get('>Artists', end)))
	data.set('group', split(extr.get('>Groups', end)))
	language := split(extr.get('>Languages', end))
	data.set('language', language)
	data.set('type', extr.get('/category/', '/'))

	if language.len > 0 {
		code := util.language_to_code(language[0])
		data.set('lang', if code != '' { v(code) } else { value.none_ })
	}

	return data
}

fn split(html string) []string {
	mut results := []string{}
	for part in text.extract_iter(html, '>', '</a>') {
		mut tag := text.remove_html(part)
		if part.contains('-gallery-tag__count') || part.contains("badge'>")
			|| part.contains("class='badge") {
			tag, _, _ = text.rpartition(tag, ' ')
		}
		results << tag
	}
	results.sort()
	return results
}

const exts = {
	'j': 'jpg'
	'p': 'png'
	'g': 'gif'
	'w': 'webp'
	'a': 'avif'
}

fn (mut x ImhentaiGallery) images(page string, emit Emit) ! {
	if x.pages == '' {
		// extract from reader page
		reader := x.request('${x.root}/g/${x.gallery_id}/1/')!.text()
		base := text.extr(reader, 'data-reader-image-base="', '"')
		data := util.json_loads(text.extr(reader, '="readerPagesJson">', '<'))!

		for img in data.iter()! {
			emit(extractor.image('${base}/${img.at('page')!}.${img.at('ext')!}', img))!
		}
		return
	}

	path, _, _ := text.rpartition(text.extr(page, 'data-src="', '"'), '/')
	base := path + '/'

	data := util.json_loads(x.pages) or { value.none_ }

	if data.is_none() {
		x.log.warning('${x.gallery_id}: Missing image data')

		cnt := text.parse_int(text.extr(page, 'id="load_pages" value="', '"'))
		for i in 1 .. cnt + 1 {
			emit(extractor.image('${base}${i}.jpg', v({
				'_fallback': v(exts.values()[1..].map('${base}${i}.${it}'))
			})))!
		}
		return
	}

	for i in 1 .. data.len() + 1 {
		info := data.at(i.str())!.str().split(',')
		if info.len != 3 {
			return value.new_error('ValueError', 'expected 3 values, got ${info.len}')
		}
		ext := exts[info[0]] or {
			return value.new_error('KeyError', value.str_repr(info[0]))
		}
		emit(extractor.image('${base}${i}.${ext}', v({
			'width':  v(text.parse_int(info[1]))
			'height': v(text.parse_int(info[2]))
		})))!
	}
}

struct ImhentaiTag {
	Imhentai
}

fn (mut x ImhentaiTag) items() ! {
	x.pagination(x.root + x.group(-2) + '/')!
}

struct ImhentaiSearch {
	Imhentai
}

fn (mut x ImhentaiSearch) items() ! {
	x.pagination(x.root + x.group(-1))!
}
