// Copyright 2026 Mike Fährmann & varenc
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractor for https://nuremberg.law.harvard.edu/
module harvardlawnuremberg

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		name:          'HarvardlawnurembergDocumentExtractor'
		category:      'harvardlawnuremberg'
		subcategory:   'document'
		directory_fmt: ['{category}', '{document_id} {slug}']
		filename_fmt:  '{document_id}_{num:>03}.{extension}'
		archive_fmt:   '{document_id}_{num}'
		root:          'https://nuremberg.law.harvard.edu'
		pattern:       r'(?:https?://)?nuremberg\.law\.harvard\.edu/documents/(\d+)-([^/?#]+)'
		example:       'https://nuremberg.law.harvard.edu/documents/12345-SLUG'
		new:           fn () Site {
			return &HarvardlawnurembergDocument{}
		}
	},
]

// HarvardlawnurembergDocument is for documents on nuremberg.law.harvard.edu
struct HarvardlawnurembergDocument {
	extractor.GalleryExtractor
mut:
	document_id string
	slug        string
}

fn (mut x HarvardlawnurembergDocument) setup() ! {
	x.document_id = x.group(0)
	x.slug = x.group(1)

	// use '?mode=image' to force image mode,
	// even though its the default, to override
	// a possible '?mode=text' in the input URL
	x.page_url = '${x.root}/documents/${x.document_id}-${x.slug}?mode=image'
}

fn (mut x HarvardlawnurembergDocument) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x HarvardlawnurembergDocument) metadata(page string) !Value {
	return v({
		'document_id': x.document_id
		'slug':        x.slug
		'title':       text.unescape(text.extr(page, 'aria-level="1">', '</h1>'))
	})
}

fn (mut x HarvardlawnurembergDocument) images(page string, emit Emit) ! {
	for div in text.extract_iter(page, '<div data-screen-url="', '</div>') {
		mut extr := text.extract_from(div)
		url := extr.get('data-full-url="', '"')
		width := text.parse_int(extr.get('data-width="', '"'))
		height := text.parse_int(extr.get('data-height="', '"'))
		emit(extractor.image(url, value.dict({
			'width':  v(width)
			'height': v(height)
		})))!
	}
}
