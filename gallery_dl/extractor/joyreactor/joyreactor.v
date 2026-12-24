// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://joyreactor.com/
module joyreactor

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?joyreactor\.c(om|c)'

// site is what the classes have in common.
const site = Class{
	category:         'joyreactor'
	basecategory:     'reactor'
	filename_fmt:     '{post_id}_{num:>02}_{file_id}{title:?_//[b:200]}.{extension}'
	root:             'https://joyreactor.com'
	request_interval: '3.0-6.0'
}

pub const classes = [
	Class{
		...site
		name:        'JoyreactorPostExtractor'
		subcategory: 'post'
		archive_fmt: '{post_id}_{num}'
		pattern:     base_pattern + r'/post/(\d+)'
		example:     'http://joyreactor.com/post/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'JoyreactorTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   '{search_tags}_{post_id}_{num}'
		pattern:       base_pattern + '(/tag/([^/?#]+)(?:/[^/?#]+)?)'
		example:       'http://joyreactor.com/tag/TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'JoyreactorUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', 'user', '{user}']
		archive_fmt:   '{post_id}_{num}'
		pattern:       base_pattern + '(/user/([^/?#]+)(?:/[^/?#]+)?)'
		example:       'http://joyreactor.com/user/USER'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'JoyreactorSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   '{search_tags}_{post_id}_{num}'
		pattern:       base_pattern + '(/search/([^/?#]+)(?:/[^/?#]+)?)'
		example:       'http://joyreactor.com/search/TAG'
		new:           extractor.unported
	},
]
