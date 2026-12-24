// Copyright 2026 Shinei Nouzen
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.sakuhentai.net/
module sakuhentai

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'SakuhentaiGalleryExtractor'
		category: 'sakuhentai'
		root:     'https://www.sakuhentai.net'
		pattern:  r'(?:https?://)?(?:www\.)?sakuhentai\.net/([^/?&#]+)/?$'
		example:  'https://www.sakuhentai.net/GALLERY-SLUG/'
		new:      fn () Site {
			return &SakuhentaiGallery{}
		}
	},
]

// SakuhentaiGallery is for image galleries from sakuhentai.net
struct SakuhentaiGallery {
	extractor.GalleryExtractor
mut:
	ld Value
}

fn (mut x SakuhentaiGallery) setup() ! {
	x.page_url = '${x.root}/${x.group(0)}/'
}

fn (mut x SakuhentaiGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x SakuhentaiGallery) metadata(page string) !Value {
	x.ld = x.extract_jsonld(page)!
	mut extr := text.extract_from(page)
	data := value.new_dict()
	data.set('gallery_id', text.parse_int(extr.get('?p=', "'")))
	data.set('title', text.unescape(extr.get('entry-title">', '<')))
	data.set('anime', name(extr.get('cat-serie"><h2 title="', '"')))
	data.set('character', name(extr.get('cat-character"><h2 title="', '"')))
	data.set('artist', name(extr.get('support-artist"><h2 title="', '"')))
	data.set('date', dt.parse_iso(x.ld.get('datePublished')))
	return data
}

// name is the title of a heading without its last word: 'NAME Hentai'.
fn name(title string) string {
	return value.slice(text.unescape(title), 0, -7)
}

fn (mut x SakuhentaiGallery) images(_ string, emit Emit) ! {
	for url in x.ld.at('image')!.iter()! {
		emit(extractor.image(url.str()))!
	}
}
