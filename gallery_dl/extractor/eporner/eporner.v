// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.eporner.com/
module eporner

import gallery_dl.dt
import gallery_dl.exception
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, v }

pub const classes = [
	Class{
		...extractor.gallery_class
		name:     'EpornerGalleryExtractor'
		category: 'eporner'
		root:     'https://www.eporner.com'
		pattern:  r'(?:https?://)?(?:www\.)?eporner\.com/gallery/(\w+)(?:/([\w-]+))?'
		example:  'https://www.eporner.com/gallery/GID/SLUG/'
		new:      fn () Site {
			return &EpornerGallery{}
		}
	},
]

struct EpornerGallery {
	extractor.GalleryExtractor
}

fn (mut x EpornerGallery) setup() ! {
	// without a slug, upstream asks for 'None'
	slug := if x.has_group(1) { x.group(1) } else { 'None' }
	x.page_url = '${x.root}/gallery/${x.group(0)}/${slug}/'
}

fn (mut x EpornerGallery) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x EpornerGallery) metadata(page string) !Value {
	if value.slice(page, 0, 240).contains('Age Verification<') {
		return exception.auth_required(['Age Verification'], resource: 'gallery')
	}
	title := text.extr(page, '<title>', ' - EPORNER</title>').trim_string_right(' Photo Gallery')

	return value.dict({
		'gallery_id':  v(x.group(0))
		'title':       v(text.unescape(title))
		'slug':        v(text.extr(page, '/gallery/', '/"').all_after_last('/'))
		'description': v(text.unescape(text.extr(page, 'name="description" content="', '"')))
		'tags':        v(text.extr(page, 'EP.ads.keywords = "', '"').split(','))
		'date':        v(dt.parse_iso(text.extr(page, '<time datetime="', '"')))
	})
}

fn (mut x EpornerGallery) images(page string, emit Emit) ! {
	album := text.extr(page, 'class="photosgrid gallerygrid"', 'id="relatedgalleries"')

	for src in text.extract_iter(album, ' src="', '"') {
		stem, _, ext := text.rpartition(src, '.')
		// Preview images have a resolution suffix.
		// E.g. "11208293-image-3_296x1000.jpg".
		// The same name, but without the suffix, leads to the full image.
		url := until(stem, stem.last_index('_'))
		name := url.all_after_last('/')
		emit(extractor.image('${url}.${ext}', v({
			'id': until(name, name.index('-'))
		})))!
	}
}

// until is Python's s[:s.find(...)]: without a result, only the last character is missing.
fn until(s string, pos ?int) string {
	return if end := pos { s[..end] } else { value.slice(s, 0, -1) }
}
