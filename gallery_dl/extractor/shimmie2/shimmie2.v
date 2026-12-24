// Copyright 2023-2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for Shimmie2 instances
module shimmie2

import gallery_dl.extractor { Class, Instance }
import gallery_dl.value { dict, v }

const family = extractor.new_family('shimmie2', [
	Instance{
		category: 'cavemanon'
		root:     'https://booru.cavemanon.xyz'
		pattern:  r'booru\.cavemanon\.xyz'
		info:     dict({
			'file_url': v('{0}/index.php?q=image/{2}.{4}')
		})
	},
	Instance{
		category: 'rule34hentai'
		root:     'https://rule34hentai.net'
		pattern:  r'rule34hentai\.net'
	},
	Instance{
		category: 'vidyapics'
		root:     'https://vidya.pics'
		pattern:  r'vidya\.pics'
	},
	Instance{
		category: 'nozrip'
		root:     'https://noz.rip/booru'
		pattern:  r'noz\.rip/booru'
	},
	Instance{
		category: 'thecollectionS'
		root:     'https://co.llection.pics'
		pattern:  r'co\.llection\.pics'
	},
	Instance{
		category: 'soybooru'
		root:     'https://soybooru.com'
		pattern:  r'soybooru\.com'
		info:     dict({
			'quote': v("'")
		})
	},
])

// base_pattern is what follows the domain in the patterns of all classes.
const base_pattern = r'/(?:index\.php\?q=/?)?'

// site is what the classes have in common.
const site = Class{
	basecategory: 'shimmie2'
	filename_fmt: '{category}_{id}{md5:?_//}.{extension}'
	archive_fmt:  '{id}'
	family:       family
}

pub const classes = [
	Class{
		...site
		name:          'Shimmie2TagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + r'post/list/([^/?#]+)(?:/(\d+))?'
		example:       'https://vidya.pics/post/list/TAG/1'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'Shimmie2PostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'post/view/(\d+)'
		example:     'https://vidya.pics/post/view/12345'
		new:         extractor.unported
	},
]
