// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://arca.live/
module arcalive

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?arca\.live'

// site is what the classes have in common.
const site = Class{
	category:         'arcalive'
	root:             'https://arca.live'
	useragent:        'net.umanle.arca.android.playstore/0.9.75'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'ArcalivePostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{boardSlug}']
		filename_fmt:  '{id}_{num}{title:? //[b:230]}.{extension}'
		archive_fmt:   '{id}_{num}'
		pattern:       base_pattern + r'/b/(?:\w+)/(\d+)'
		example:       'https://arca.live/b/breaking/123456789'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ArcaliveBoardExtractor'
		subcategory: 'board'
		pattern:     base_pattern + r'/b/([^/?#]+)/?(?:\?([^#]+))?$'
		example:     'https://arca.live/b/breaking'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ArcaliveUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/u/@([^/?#]+)/?(?:\?([^#]+))?$'
		example:     'https://arca.live/u/@USER'
		new:         extractor.unported
	},
]
