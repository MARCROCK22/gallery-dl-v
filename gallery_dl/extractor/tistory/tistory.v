// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.tistory.com/
module tistory

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?!www\.)([\w-]+)\.tistory\.com'

// site is what the classes have in common.
const site = Class{
	category: 'tistory'
	root:     'https://www.tistory.com'
}

pub const classes = [
	Class{
		...site
		name:        'TistoryBlogExtractor'
		subcategory: 'blog'
		pattern:     base_pattern + r'/(?:$|\?|#)'
		example:     'https://USER.tistory.com/'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'TistoryArticleExtractor'
		subcategory:   'article'
		directory_fmt: ['{category}', '{blog}', '{date:%Y-%m-%d}{id:? //} {title}']
		filename_fmt:  '{num:>02} {filename}.{extension}'
		archive_fmt:   '{txid}/{num}'
		pattern:       base_pattern + r'/(\d+|entry/[^/?#]+)'
		example:       'https://USER.tistory.com/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'TistoryDirectLinkExtractor'
		subcategory: 'direct-link'
		pattern:     r'(?:https?://)?(?:cfile\d+\.\w+\.(?:tistory\.com|daum\.net)/(?:original|image|attach|media)|t\d+\.daumcdn\.net/cfile/tistory)/\w+'
		example:     'http://cfile1.uf.tistory.com/original/0246813579ACEBDF'
		new:         extractor.unported
	},
]
