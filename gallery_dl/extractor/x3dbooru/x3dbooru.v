// Copyright 2015-2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for http://behoimi.org/
module x3dbooru

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:     '3dbooru'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}_{md5}.{extension}'
	root:         'http://behoimi.org'
}

pub const classes = [
	Class{
		...site
		name:          '_3dbooruTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   't_{search_tags}_{id}'
		pattern:       r'(?:https?://)?(?:www\.)?behoimi\.org/post(?:/(?:index)?)?\?tags=(?P<tags>[^&#]+)'
		example:       'http://behoimi.org/post?tags=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          '_3dbooruPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       r'(?:https?://)?(?:www\.)?behoimi\.org/pool/show/(?P<pool>\d+)'
		example:       'http://behoimi.org/pool/show/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        '_3dbooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     r'(?:https?://)?(?:www\.)?behoimi\.org/post/show/(?P<post>\d+)'
		example:     'http://behoimi.org/post/show/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          '_3dbooruPopularExtractor'
		subcategory:   'popular'
		directory_fmt: ['{category}', 'popular', '{scale}', '{date}']
		archive_fmt:   'P_{scale[0]}_{date}_{id}'
		pattern:       r'(?:https?://)?(?:www\.)?behoimi\.org/post/popular_(?P<scale>by_(?:day|week|month)|recent)(?:\?(?P<query>[^#]*))?'
		example:       'http://behoimi.org/post/popular_by_month'
		new:           extractor.unported
	},
]
