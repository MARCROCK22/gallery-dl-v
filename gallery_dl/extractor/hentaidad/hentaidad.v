// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hentaidad.com/
module hentaidad

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?hentaidad\.com'

// site is what the classes have in common.
const site = Class{
	category: 'hentaidad'
	root:     'https://hentaidad.com'
}

pub const classes = [
	Class{
		...site
		name:          'HentaidadGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{gallery_id:?/ /}{title}']
		filename_fmt:  '{num:>04}.{extension}'
		archive_fmt:   '{gallery_id|slug}_{num}'
		pattern:       base_pattern + r'(/(?!search\b|hentai/)[\w-]*)'
		example:       'https://hentaidad.com/SLUG-12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'HentaidadSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/search/?\?([^#]+)'
		example:     'https://hentaidad.com/search?q=QUERY'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'HentaidadTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + '/hentai/(.+)'
		example:     'https://hentaidad.com/hentai/TAG'
		new:         extractor.unported
	},
]
