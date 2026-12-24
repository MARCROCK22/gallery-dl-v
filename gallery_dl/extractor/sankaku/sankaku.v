// Copyright 2014-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://sankaku.app/
module sankaku

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:(?:chan|www|beta|black|white)\.sankakucomplex\.com|sankaku\.app)(?:/[a-z]{2}(?:[-_][A-Z]{2})?)?'

// site is what the classes have in common.
const site = Class{
	category:     'sankaku'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	root:         'https://sankaku.app'
}

pub const classes = [
	Class{
		...site
		name:          'SankakuTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'(?:/posts)?/?\?([^#]*)'
		example:       'https://sankaku.app/?tags=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'SankakuPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool[id]} {pool[name_en]}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       base_pattern + r'/(?:books|pools?/show)/(\w+)'
		example:       'https://sankaku.app/books/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'SankakuPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/posts?(?:/show)?/(\w+)'
		example:     'https://sankaku.app/post/show/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'SankakuBooksExtractor'
		subcategory: 'books'
		pattern:     base_pattern + r'/books/?\?([^#]*)'
		example:     'https://sankaku.app/books?tags=TAG'
		new:         extractor.unported
	},
]
