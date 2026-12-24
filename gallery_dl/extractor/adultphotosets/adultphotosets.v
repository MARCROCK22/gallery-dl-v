// Copyright 2026 w43322
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://adultphotosets.best/
module adultphotosets

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?adultphotosets\.best'

// site is what the classes have in common.
const site = Class{
	category:         'adultphotosets'
	root:             'https://adultphotosets.best'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:          'AdultphotosetsGalleryExtractor'
		subcategory:   'gallery'
		parent:        true
		directory_fmt: ['{category}', '{title} ({gallery_id})']
		pattern:       base_pattern + r'/(?:(amateur-photo|hentai-pictures|(?:alternative|artistic|softcore|hardcore|lesbian)-photo-sets)/)?(\d+)-([^/?#]+)\.html'
		example:       'https://adultphotosets.best/hardcore-photo-sets/123-TITLE.html'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'AdultphotosetsTagExtractor'
		subcategory: 'tag'
		pattern:     base_pattern + r'(/tags/([^/?#]+)(?:/page/\d+)?)'
		example:     'https://adultphotosets.best/tags/TAG/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'AdultphotosetsCategoryExtractor'
		subcategory: 'category'
		pattern:     base_pattern + r'(/(amateur-photo|hentai-pictures|(?:alternative|artistic|softcore|hardcore|lesbian)-photo-sets)(?:/page/\d+)?)/?$'
		example:     'https://adultphotosets.best/softcore-photo-sets/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'AdultphotosetsHomeExtractor'
		subcategory: 'home'
		pattern:     base_pattern + r'(/page/\d+)?/?$'
		example:     'https://adultphotosets.best/'
		new:         extractor.unported
	},
]
