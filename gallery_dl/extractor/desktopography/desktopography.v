// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://desktopography.net/
module desktopography

import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.value { v }

const base_pattern = r'(?:https?://)?desktopography\.net'

// site is what the classes have in common.
const site = Class{
	category:    'desktopography'
	archive_fmt: '{filename}'
	root:        'https://desktopography.net'
}

pub const classes = [
	Class{
		...site
		name:        'DesktopographySiteExtractor'
		subcategory: 'site'
		pattern:     base_pattern + '/\$'
		example:     'https://desktopography.net/'
		new:         fn () Site {
			return &DesktopographySite{}
		}
	},
	Class{
		...site
		name:        'DesktopographyExhibitionExtractor'
		subcategory: 'exhibition'
		pattern:     base_pattern + '/exhibition-([^/?#]+)/'
		example:     'https://desktopography.net/exhibition-2020/'
		new:         fn () Site {
			return &DesktopographyExhibition{}
		}
	},
	Class{
		...site
		name:        'DesktopographyEntryExtractor'
		subcategory: 'entry'
		pattern:     base_pattern + r'/portfolios/([\w-]+)'
		example:     'https://desktopography.net/portfolios/NAME/'
		new:         fn () Site {
			return &DesktopographyEntry{}
		}
	},
]

struct DesktopographySite {
	extractor.Extractor
}

fn (mut x DesktopographySite) items() ! {
	page := x.request(x.root)!.text()
	data := value.dict({
		'_extractor': v('DesktopographyExhibitionExtractor')
	})

	for exhibition_year in text.extract_iter(page,
		'<a href="https://desktopography.net/exhibition-', '/">') {
		url := x.root + '/exhibition-' + exhibition_year + '/'
		x.yield_queue(url, data)!
	}
}

struct DesktopographyExhibition {
	extractor.Extractor
mut:
	year string
}

fn (mut x DesktopographyExhibition) setup() ! {
	x.year = x.group(0)
}

fn (mut x DesktopographyExhibition) items() ! {
	base_entry_url := 'https://desktopography.net/portfolios/'
	page := x.request('${x.root}/exhibition-${x.year}/')!.text()

	data := value.dict({
		'_extractor': v('DesktopographyEntryExtractor')
		'year':       v(x.year)
	})

	for entry_url in text.extract_iter(page, '<a class="overlay-background" href="' +
		base_entry_url, '">') {
		x.yield_queue(base_entry_url + entry_url, data)!
	}
}

struct DesktopographyEntry {
	extractor.Extractor
mut:
	entry string
}

fn (mut x DesktopographyEntry) setup() ! {
	x.entry = x.group(0)
}

fn (mut x DesktopographyEntry) items() ! {
	page := x.request('${x.root}/portfolios/${x.entry}')!.text()

	entry_data := value.dict({
		'entry': v(x.entry)
	})
	x.yield_directory(entry_data)!

	for image_data in text.extract_iter(page,
		'<a target="_blank" href="https://desktopography.net', '">') {
		path, _, filename := text.partition(image_data, '" class="wallpaper-button" download="')
		text.nameext_from_url(filename, entry_data)
		x.yield_url(x.root + path, entry_data)!
	}
}
