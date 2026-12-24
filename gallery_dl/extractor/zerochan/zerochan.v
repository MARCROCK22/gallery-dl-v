// Copyright 2022-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.zerochan.net/
module zerochan

import gallery_dl.extractor { Class }
import gallery_dl.util

const base_pattern = r'(?:https?://)?(?:www\.)?zerochan\.net'

// site is what the classes have in common.
const site = Class{
	category:         'zerochan'
	basecategory:     'booru'
	filename_fmt:     '{id}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://www.zerochan.net'
	cookies_domain:   '.zerochan.net'
	useragent:        util.useragent_gallerydl
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'ZerochanTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + r'/(?!\d+$)([^/?#]+)/?(?:\?([^#]+))?'
		example:       'https://www.zerochan.net/TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'ZerochanImageExtractor'
		subcategory: 'image'
		pattern:     base_pattern + r'/(\d+)'
		example:     'https://www.zerochan.net/12345'
		new:         extractor.unported
	},
]
