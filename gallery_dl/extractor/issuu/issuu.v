// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://issuu.com/
module issuu

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value }

// site is what the classes have in common.
const site = Class{
	category: 'issuu'
	root:     'https://issuu.com'
}

pub const classes = [
	Class{
		...site
		name:          'IssuuPublicationExtractor'
		subcategory:   'publication'
		directory_fmt: ['{category}', '{document[username]}',
			'{document[date]:%Y-%m-%d} {document[title]}']
		filename_fmt:  '{num:>03}.{extension}'
		archive_fmt:   '{document[publicationId]}_{num}'
		pattern:       r'(?:https?://)?issuu\.com(/[^/?#]+/docs/[^/?#]+)'
		example:       'https://issuu.com/issuu/docs/TITLE/'
		new:           fn () Site {
			return &IssuuPublication{}
		}
	},
	Class{
		...site
		name:        'IssuuUserExtractor'
		subcategory: 'user'
		pattern:     r'(?:https?://)?issuu\.com/([^/?#]+)(?:/(\d*))?$'
		example:     'https://issuu.com/USER'
		new:         fn () Site {
			return &IssuuUser{}
		}
	},
]

struct IssuuPublication {
	extractor.GalleryExtractor
mut:
	count int
	base_ string
}

fn (mut x IssuuPublication) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x IssuuPublication) metadata(page string) !Value {
	html := text.extr(page, r'\"initialDocumentData\":', r',\"initialPageNumber')
	data := util.json_loads(text.unescape(html.replace(r'\"', '"')))!

	doc := data.at('document')!
	doc.set('date', dt.parse_iso(doc.at('originalPublishDateInISOString')!))

	split_path(doc) or { x.log.traceback(err) }

	x.count = int(text.parse_int(doc.at('pageCount')!))
	x.base_ = 'https://image.isu.pub/${doc.at('revisionId')!}-${doc.at('publicationId')!}/jpg/page_'

	return value.dict({
		'document': doc
	})
}

// split_path replaces the 'path' of a document with its parts.
fn split_path(doc Value) ! {
	path := doc.at('path')!
	doc.delete('path')
	doc.set('username', path.at('username')!)
	doc.set('documentName', path.at('documentName')!)
}

fn (mut x IssuuPublication) images(page string, emit Emit) ! {
	for i in 1 .. x.count + 1 {
		emit(extractor.image('${x.base_}${i}.jpg'))!
	}
}

struct IssuuUser {
	extractor.Extractor
}

fn (mut x IssuuUser) items() ! {
	base := '${x.root}/${x.group(0)}'
	mut pnum := text.parse_int(x.group(1), 1)

	for {
		docs := x.docs(if pnum > 1 { '${base}/${pnum}' } else { base }) or {
			x.log.traceback(err)
			return
		}

		for publication in docs.iter()! {
			url := x.root + '/' + publication.at('uri')!.str()
			publication.set('_extractor', 'IssuuPublicationExtractor')
			x.yield_queue(url, publication)!
		}

		if docs.len() < 48 {
			return
		}
		pnum++
	}
}

fn (mut x IssuuUser) docs(url string) !Value {
	html := x.request(url)!.text()
	data := text.extr(html, r'\"docs\":', '}],')
	return util.json_loads(data.replace(r'\"', '"') + '}]')!
}
