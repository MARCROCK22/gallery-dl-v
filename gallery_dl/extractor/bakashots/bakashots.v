// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://compare.bakashots.me/
module bakashots

import gallery_dl.dt
import gallery_dl.extractor { Class, Site }
import gallery_dl.text
import gallery_dl.util
import gallery_dl.value { Emit, Value, dict, v }

const base_pattern = r'(?:https?://)?compare\.bakashots\.me'

// site is what the classes have in common.
const site = Class{
	category: 'bakashots'
	root:     'https://compare.bakashots.me'
}

pub const classes = [
	Class{
		...site
		name:          'BakashotsComparisonExtractor'
		subcategory:   'comparison'
		directory_fmt: ['{category}', '{set_id} {title}']
		filename_fmt:  '{num:>02}.{extension}'
		archive_fmt:   '{set_id}_{num}'
		pattern:       base_pattern + r'(/compare\.php\?setId=(\d+))'
		example:       'https://compare.bakashots.me/compare.php?setId=12345'
		new:           fn () Site {
			return &BakashotsComparison{}
		}
	},
	Class{
		...site
		name:        'BakashotsSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search\.php\?([^#]+)'
		example:     'https://compare.bakashots.me/search.php?searchTherms=QUERY'
		new:         fn () Site {
			return &BakashotsSearch{}
		}
	},
]

// BakashotsComparison is for bakashots comparisons.
struct BakashotsComparison {
	extractor.GalleryExtractor
mut:
	data Value
}

fn (mut x BakashotsComparison) items() ! {
	extractor.gallery_items(mut x)!
}

fn (mut x BakashotsComparison) metadata(page string) !Value {
	mut extr := text.extract_from(page)
	x.data = util.json_loads(extr.get('var G_imageLists =', ';\n'))!

	return dict({
		'set_id': v(text.parse_int(x.group(1)))
		'title':  v(text.unescape(extr.get('<title>', '<')))
		'date':   v(dt.parse(extr.get('>Added: ', ' ('), '%d/%m/%Y at %H:%M:%S'))
	})
}

fn (mut x BakashotsComparison) images(page string, emit Emit) ! {
	for comparison in x.data.iter()! {
		for image in comparison.at('images')!.iter()! {
			emit(extractor.image(x.root + image.at('url')!.to_str()!, image.merge(dict({
				'comparison_id': comparison.get('comparison_id')
				'extension':     v('png')
			}))))!
		}
	}
}

// BakashotsSearch is for bakashots search results.
struct BakashotsSearch {
	extractor.Extractor
}

fn (mut x BakashotsSearch) items() ! {
	data := dict({
		'_extractor': v('BakashotsComparisonExtractor')
	})
	base := x.root + '/compare.php?setId='

	url := x.root + '/search.php'
	params := text.parse_query(x.group(0))
	mut num := text.parse_int(params.get('page'), 0)
	params.set('page', num)

	for {
		page := x.request(url, params: params)!.text()

		for set_id in text.extract_iter(page, 'href="/compare.php?setId=', '"') {
			x.yield_queue(base + set_id, data)!
		}

		if !page.contains('>Next >><') {
			break
		}
		num++
		params.set('page', num)
	}
}
