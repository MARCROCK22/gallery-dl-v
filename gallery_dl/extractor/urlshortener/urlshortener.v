// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for general-purpose URL shorteners
module urlshortener

import gallery_dl.extractor { Class, Instance }
import gallery_dl.value { dict }

const family = extractor.new_family('urlshortener', [
	Instance{
		category: 'bitly'
		root:     'https://bit.ly'
		pattern:  r'bit\.ly'
	},
	Instance{
		category: 'tco'
		root:     'https://t.co'
		pattern:  r't\.co'
		info:     dict({
			'headers': dict({
				'User-Agent': value.none_
			})
		})
	},
])

pub const classes = [
	Class{
		name:         'UrlshortenerLinkExtractor'
		subcategory:  'link'
		basecategory: 'urlshortener'
		family:       family
		pattern:      '(/[^/?#]+)'
		example:      'https://bit.ly/abcde'
		new:          extractor.unported
	},
]
