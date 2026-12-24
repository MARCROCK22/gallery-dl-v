// Copyright 2015-2023 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for http://behoimi.org/
module x3dbooru

import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.extractor.moebooru
import gallery_dl.value { Emit, dict, v }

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
		new:           fn () Site {
			return &X3dbooruTag{}
		}
	},
	Class{
		...site
		name:          '_3dbooruPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       r'(?:https?://)?(?:www\.)?behoimi\.org/pool/show/(?P<pool>\d+)'
		example:       'http://behoimi.org/pool/show/12345'
		new:           fn () Site {
			return &X3dbooruPool{}
		}
	},
	Class{
		...site
		name:        '_3dbooruPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     r'(?:https?://)?(?:www\.)?behoimi\.org/post/show/(?P<post>\d+)'
		example:     'http://behoimi.org/post/show/12345'
		new:         fn () Site {
			return &X3dbooruPost{}
		}
	},
	Class{
		...site
		name:          '_3dbooruPopularExtractor'
		subcategory:   'popular'
		directory_fmt: ['{category}', 'popular', '{scale}', '{date}']
		archive_fmt:   'P_{scale[0]}_{date}_{id}'
		pattern:       r'(?:https?://)?(?:www\.)?behoimi\.org/post/popular_(?P<scale>by_(?:day|week|month)|recent)(?:\?(?P<query>[^#]*))?'
		example:       'http://behoimi.org/post/popular_by_month'
		new:           fn () Site {
			return &X3dbooruPopular{}
		}
	},
]

// init is what the _init() of all classes does.
fn init_(mut x moebooru.MoebooruExtractor) ! {
	x.init()!
	x.session.headers.set('Referer', 'http://behoimi.org/post/show/')
	x.session.headers.set('Accept-Encoding', 'identity')
}

struct X3dbooruTag {
	moebooru.MoebooruTag
}

fn (mut x X3dbooruTag) init() ! {
	init_(mut x.MoebooruExtractor)!
}

fn (mut x X3dbooruTag) items() ! {
	booru.items(mut x)!
}

fn (mut x X3dbooruTag) posts(emit Emit) ! {
	params := dict({
		'tags': v(x.tags_)
	})
	x.pagination(x.root + '/post/index.json', params, emit)!
}

struct X3dbooruPool {
	moebooru.MoebooruPool
}

fn (mut x X3dbooruPool) init() ! {
	init_(mut x.MoebooruExtractor)!
}

fn (mut x X3dbooruPool) items() ! {
	booru.items(mut x)!
}

fn (mut x X3dbooruPool) posts(emit Emit) ! {
	params := dict({
		'tags': v('pool:' + x.pool_id)
	})
	x.pagination(x.root + '/post/index.json', params, emit)!
}

struct X3dbooruPost {
	moebooru.MoebooruPost
}

fn (mut x X3dbooruPost) init() ! {
	init_(mut x.MoebooruExtractor)!
}

fn (mut x X3dbooruPost) items() ! {
	booru.items(mut x)!
}

fn (mut x X3dbooruPost) posts(emit Emit) ! {
	// Upstream reads `self.post_id`, which nothing sets anymore.
	return value.new_error('AttributeError', "'_3dbooruPostExtractor' object has no attribute 'post_id'")
}

struct X3dbooruPopular {
	moebooru.MoebooruPopular
}

fn (mut x X3dbooruPopular) init() ! {
	init_(mut x.MoebooruExtractor)!
}

fn (mut x X3dbooruPopular) items() ! {
	booru.items(mut x)!
}
