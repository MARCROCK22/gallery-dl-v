// Copyright 2021-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://architizer.com/
module architizer

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { Emit, Value, new_dict, v }

// site is what the classes have in common.
const site = Class{
	category: 'architizer'
	root:     'https://architizer.com'
}

pub const classes = [
	Class{
		...site
		name:          'ArchitizerProjectExtractor'
		subcategory:   'project'
		directory_fmt: ['{category}', '{firm}', '{title}']
		archive_fmt:   '{gid}_{num}'
		pattern:       r'(?:https?://)?architizer\.com/projects/([^/?#]+)'
		example:       'https://architizer.com/projects/NAME/'
		new:           fn () Site {
			return &Project{}
		}
	},
	Class{
		...site
		name:        'ArchitizerFirmExtractor'
		subcategory: 'firm'
		pattern:     r'(?:https?://)?architizer\.com/firms/([^/?#]+)'
		example:     'https://architizer.com/firms/NAME/'
		new:         fn () Site {
			return &Firm{}
		}
	},
]

// Project is for project pages on architizer.com
struct Project {
	extractor.GalleryExtractor
}

fn (mut x Project) setup() ! {
	x.page_url = '${x.root}/projects/${x.group(0)}/'
}

fn (mut x Project) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x Project) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	extr.get('id="Pages"', '')

	data := new_dict()
	data.set('title', extr.get("data-name='", "'"))
	data.set('slug', extr.get("data-slug='", "'"))
	data.set('gid', extr.get("data-gid='", "'").all_after_last('.'))
	data.set('firm', extr.get("data-firm-leaders-str='", "'"))
	data.set('location', text.strip(extr.get('<h2>', '<')))
	data.set('type', text.unescape(text.remove_html(extr.get('<div class="title">Type</div>',
		'<br'))))
	data.set('status', text.remove_html(extr.get('<div class="title">STATUS</div>', '</')))
	data.set('year', text.remove_html(extr.get('<div class="title">YEAR</div>', '</')))
	data.set('size', text.remove_html(extr.get('<div class="title">SIZE</div>', '</')))
	data.set('description', text.unescape(extr.get('<span class="copy js-copy">', '</span></div>').replace('<br />',
		'\n')))
	return data
}

fn (mut x Project) images(page string, emit Emit) ! {
	for url in text.extract_iter(page, 'property="og:image:secure_url" content="', '?') {
		emit(extractor.image(url))!
	}
}

// Firm is for all projects of a firm
struct Firm {
	extractor.Extractor
}

fn (mut x Firm) items() ! {
	page := x.request('${x.root}/firms/${x.group(0)}/?requesting_merlin=pages')!.text()
	data := value.dict({
		'_extractor': v('ArchitizerProjectExtractor')
	})

	for project in text.extract_iter(page, '<a href="/projects/', '"') {
		if !project.starts_with('q/') {
			x.yield_queue('${x.root}/projects/${project}', data)!
		}
	}
}
