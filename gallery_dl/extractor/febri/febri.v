// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://febri.jp/
module febri

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?febri\.jp'

// site is what the classes have in common.
const site = Class{
	category:      'febri'
	directory_fmt: ['{category}', '{date:%Y.%m.%d} {title}']
	filename_fmt:  '{num:>02}{caption:? //}.{extension}'
	archive_fmt:   '{slug}-{num}'
	root:          'https://febri.jp'
}

pub const classes = [
	Class{
		...site
		name:        'FebriArticleExtractor'
		subcategory: 'article'
		pattern:     base_pattern + '/topics/([^/?#]+)'
		example:     'https://febri.jp/topics/TITLE/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FebriTopicsExtractor'
		subcategory: 'topics'
		pattern:     base_pattern + r'/topics(?:/page/(\d+))?/?'
		example:     'https://febri.jp/topics/'
		new:         extractor.unported
	},
]
