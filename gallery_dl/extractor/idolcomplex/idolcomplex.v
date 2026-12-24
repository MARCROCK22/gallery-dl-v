// Copyright 2018-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.idolcomplex.com/
module idolcomplex

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?idol(?:\.sankaku)?complex\.com(?:/[a-z]{2}(?:[-_][A-Z]{2})?)?'

// site is what the classes have in common.
const site = Class{
	category:       'idolcomplex'
	basecategory:   'booru'
	filename_fmt:   '{category}_{id}_{md5}.{extension}'
	root:           'https://www.idolcomplex.com'
	cookies_domain: '.idolcomplex.com'
}

pub const classes = [
	Class{
		...site
		name:          'IdolcomplexTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       base_pattern + r'(?:/posts)?/?\?([^#]*)'
		example:       'https://www.idolcomplex.com/en/posts?tags=TAGS'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'IdolcomplexPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool[id]} {pool[name_en]}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       base_pattern + r'/pools?/(?:show/)?(\w+)'
		example:       'https://www.idolcomplex.com/en/pools/0123456789abcdef'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'IdolcomplexPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/posts?(?:/show)?/(\w+)'
		example:     'https://www.idolcomplex.com/en/posts/0123456789abcdef'
		new:         extractor.unported
	},
]
