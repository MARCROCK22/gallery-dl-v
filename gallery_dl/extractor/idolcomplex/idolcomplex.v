// Copyright 2018-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.idolcomplex.com/
module idolcomplex

import gallery_dl.extractor { Class, Site }
import gallery_dl.extractor.booru
import gallery_dl.extractor.sankaku

const base_pattern = r'(?:https?://)?(?:(?:www\.)?idol|i(?:dol|api)\.sankaku)complex\.com(?:/[a-z]{2}(?:[-_][A-Z]{2})?)?'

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
		new:           fn () Site {
			return &IdolcomplexTag{}
		}
	},
	Class{
		...site
		name:          'IdolcomplexPoolExtractor'
		subcategory:   'pool'
		directory_fmt: ['{category}', 'pool', '{pool[id]} {pool[name_en]}']
		archive_fmt:   'p_{pool}_{id}'
		pattern:       base_pattern + r'/pools?/(?:show/)?(\w+)'
		example:       'https://www.idolcomplex.com/en/pools/0123456789abcdef'
		new:           fn () Site {
			return &IdolcomplexPool{}
		}
	},
	Class{
		...site
		name:        'IdolcomplexPostExtractor'
		subcategory: 'post'
		archive_fmt: '{id}'
		pattern:     base_pattern + r'/posts?(?:/show)?/(\w+)'
		example:     'https://www.idolcomplex.com/en/posts/0123456789abcdef'
		new:         fn () Site {
			return &IdolcomplexPost{}
		}
	},
]

// init_ is what the _init() of all classes does.
fn init_(mut x sankaku.SankakuExtractor) ! {
	x.api = sankaku.new_api(mut x.BooruExtractor)!
	x.api.root = 'https://i.sankakuapi.com'
	x.api.headers.set('Origin', x.root)
}

// IdolcomplexTag extracts idolcomplex tag searches.
struct IdolcomplexTag {
	sankaku.SankakuTag
}

fn (mut x IdolcomplexTag) init() ! {
	init_(mut x.SankakuExtractor)!
}

fn (mut x IdolcomplexTag) items() ! {
	booru.items(mut x)!
}

// IdolcomplexPool extracts idolcomplex pools.
struct IdolcomplexPool {
	sankaku.SankakuPool
}

fn (mut x IdolcomplexPool) init() ! {
	init_(mut x.SankakuExtractor)!
}

fn (mut x IdolcomplexPool) items() ! {
	booru.items(mut x)!
}

// IdolcomplexPost extracts individual idolcomplex posts.
struct IdolcomplexPost {
	sankaku.SankakuPost
}

fn (mut x IdolcomplexPost) init() ! {
	init_(mut x.SankakuExtractor)!
}

fn (mut x IdolcomplexPost) items() ! {
	booru.items(mut x)!
}
