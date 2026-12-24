// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://hatenablog.com
module hatenablog

import gallery_dl.extractor { Class }

const base_pattern = r'(?:hatenablog:https?://([^/?#]+)|(?:https?://)?([\w-]+\.(?:hatenablog\.(?:com|jp)|hatenadiary\.com|hateblo\.jp)))'

// site is what the classes have in common.
const site = Class{
	category:      'hatenablog'
	directory_fmt: ['{category}', '{domain}']
	filename_fmt:  '{category}_{domain}_{entry}_{num:>02}.{extension}'
	archive_fmt:   '{filename}'
}

pub const classes = [
	Class{
		...site
		name:        'HatenablogEntryExtractor'
		subcategory: 'entry'
		pattern:     base_pattern + r'/entry/([^?#]+)(?:\?([^#]*))?(?:#.*)?$'
		example:     'https://BLOG.hatenablog.com/entry/PATH'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'HatenablogHomeExtractor'
		subcategory: 'home'
		pattern:     base_pattern + r'(/?)(?:\?([^#]*))?(?:#.*)?$'
		example:     'https://BLOG.hatenablog.com'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'HatenablogArchiveExtractor'
		subcategory: 'archive'
		pattern:     base_pattern + r'(/archive(?:/\d+(?:/\d+(?:/\d+)?)?|/category/[^?#]+)?)(?:\?([^#]*))?(?:#.*)?$'
		example:     'https://BLOG.hatenablog.com/archive/2024'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'HatenablogSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'(/search)(?:\?([^#]*))?(?:#.*)?$'
		example:     'https://BLOG.hatenablog.com/search?q=QUERY'
		new:         extractor.unported
	},
]
