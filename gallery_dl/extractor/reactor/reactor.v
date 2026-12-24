// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Generic extractors for *reactor sites
module reactor

import gallery_dl.extractor { Class, Instance }

const family = extractor.new_family('reactor', [
	Instance{
		category: 'reactor'
		root:     'http://reactor.cc'
		pattern:  r'(?:[^/.]+\.)?reactor\.cc'
	},
	Instance{
		category: 'pornreactor'
		root:     'http://pornreactor.cc'
		pattern:  r'(?:www\.)?(?:pornreactor\.cc|fapreactor.com)'
	},
	Instance{
		category: 'thatpervert'
		root:     'http://thatpervert.com'
		pattern:  r'thatpervert\.com'
	},
])

// site is what the classes have in common.
const site = Class{
	basecategory:     'reactor'
	filename_fmt:     '{post_id}_{num:>02}{title[:100]:?_//}.{extension}'
	request_interval: '3.0-6.0'
	family:           family
}

pub const classes = [
	Class{
		...site
		name:          'ReactorTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		archive_fmt:   '{search_tags}_{post_id}_{num}'
		pattern:       '/tag/([^/?#]+)(?:/[^/?#]+)?'
		example:       'http://reactor.cc/tag/TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ReactorSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', 'search', '{search_tags}']
		archive_fmt:   's_{search_tags}_{post_id}_{num}'
		pattern:       r'/search(?:/|\?q=)([^/?#]+)'
		example:       'http://reactor.cc/search?q=QUERY'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'ReactorUserExtractor'
		subcategory:   'user'
		directory_fmt: ['{category}', 'user', '{user}']
		archive_fmt:   '{post_id}_{num}'
		pattern:       '/user/([^/?#]+)'
		example:       'http://reactor.cc/user/USER'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ReactorPostExtractor'
		subcategory: 'post'
		archive_fmt: '{post_id}_{num}'
		pattern:     r'/post/(\d+)'
		example:     'http://reactor.cc/post/12345'
		new:         extractor.unported
	},
]
