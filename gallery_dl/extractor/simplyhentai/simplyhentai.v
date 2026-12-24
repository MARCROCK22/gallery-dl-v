// Copyright 2018-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.simply-hentai.com/
module simplyhentai

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?simply-hentai\.com'

// site is what the classes have in common.
const site = Class{
	category: 'simplyhentai'
	root:     'https://www.simply-hentai.com'
	browser:  'firefox'
}

pub const classes = [
	Class{
		...site
		name:        'SimplyhentaiSeriesExtractor'
		subcategory: 'series'
		pattern:     base_pattern + r'/series/([^/?#]+)(?:/tag-([^/?#]+))?(?:/sort-([^/?#]+))?(?:/page-(\d+))?(?:\?([^#]+))?'
		example:     'https://www.simply-hentai.com/series/SLUG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SimplyhentaiMangaExtractor'
		subcategory: 'manga'
		pattern:     base_pattern + r'/2-mangas(?:/sort-([^/?#]+))?(?:/page-(\d+))?(?:\?([^#]+))?'
		example:     'https://www.simply-hentai.com/2-mangas'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SimplyhentaiTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'/(parody|tag|character|collection|artist|translator)/([^/?#]+)(?:/tag-([^/?#]+))?(?:/sort-([^/?#]+))?(?:/page-(\d+))?(?:\?([^#]+))?'
		example:     'https://www.simply-hentai.com/tag/TAG'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SimplyhentaiLanguageExtractor'
		subcategory: 'language'
		pattern:     base_pattern + r'/language/([^/?#]+)(?:/sort-([^/?#]+))?(?:/page-(\d+))?(?:\?([^#]+))?'
		example:     'https://www.simply-hentai.com/language/LANG'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'SimplyhentaiGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{gallery_id} {title}']
		filename_fmt:  '{category}_{gallery_id}_{num:>03}.{extension}'
		archive_fmt:   '{id}'
		pattern:       base_pattern + '/[^/?#]+/([^/?#]+)'
		example:       'https://www.simply-hentai.com/SERIES/SLUG'
		new:           extractor.unported
	},
]
