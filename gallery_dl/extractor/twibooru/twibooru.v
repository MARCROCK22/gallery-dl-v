// Copyright 2022-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://twibooru.org/
module twibooru

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?twibooru\.org'

// site is what the classes have in common.
const site = Class{
	category:         'twibooru'
	basecategory:     'philomena'
	filename_fmt:     '{id}_{filename}.{extension}'
	archive_fmt:      '{id}'
	root:             'https://twibooru.org'
	request_interval: '6.0-6.1'
}

pub const classes = [
	Class{
		...site
		name:             'TwibooruPostExtractor'
		subcategory:      'post'
		request_interval: '0.5-1.5'
		pattern:          base_pattern + r'/(\d+)'
		example:          'https://twibooru.org/12345'
		new:              extractor.unported
	},
	Class{
		...site
		name:          'TwibooruSearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + r'/(?:search/?\?([^#]+)|tags/([^/?#]+))'
		example:       'https://twibooru.org/search?q=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'TwibooruGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', 'galleries', '{gallery[id]} {gallery[title]}']
		pattern:       base_pattern + r'/galleries/(\d+)'
		example:       'https://twibooru.org/galleries/12345'
		new:           extractor.unported
	},
]
