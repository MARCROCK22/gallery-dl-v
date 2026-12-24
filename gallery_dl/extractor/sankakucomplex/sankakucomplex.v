// Copyright 2019-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://news.sankakucomplex.com/
module sankakucomplex

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'sankakucomplex'
	root:     'https://news.sankakucomplex.com'
}

pub const classes = [
	Class{
		...site
		name:          'SankakucomplexArticleExtractor'
		subcategory:   'article'
		directory_fmt: ['{category}', '{date:%Y-%m-%d} {title}']
		archive_fmt:   '{date:%Y%m%d}_{filename}'
		pattern:       r'(?:https?://)?(?:news|www)\.sankakucomplex\.com/(\d\d\d\d/\d\d/\d\d/[^/?#]+)'
		example:       'https://news.sankakucomplex.com/1970/01/01/TITLE'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'SankakucomplexTagExtractor'
		subcategory: 'tag'
		pattern:     r'(?:https?://)?(?:news|www)\.sankakucomplex\.com/((?:tag|category|author)/[^/?#]+)'
		example:     'https://news.sankakucomplex.com/tag/TAG/'
		new:         extractor.unported
	},
]
