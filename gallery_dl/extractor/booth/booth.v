// Copyright 2025 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://booth.pm/
module booth

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category:         'booth'
	directory_fmt:    ['{category}', '{shop[name]}', '{id} {name}']
	filename_fmt:     '{num:>02} {filename}.{extension}'
	archive_fmt:      '{id}_{filename}'
	root:             'https://booth.pm'
	request_interval: '0.5-1.5'
}

pub const classes = [
	Class{
		...site
		name:        'BoothItemExtractor'
		subcategory: 'item'
		pattern:     r'(?:https?://)?(?:[\w-]+\.)?booth\.pm/(?:[a-z]{2}(?:-[^/?#]+)?/)?items/(\d+)'
		example:     'https://booth.pm/ja/items/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BoothShopExtractor'
		subcategory: 'shop'
		pattern:     r'(?:https?://)?([\w-]+\.)booth\.pm/'
		example:     'https://SHOP.booth.pm/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'BoothCategoryExtractor'
		subcategory: 'category'
		pattern:     r'(?:https?://)?booth\.pm(/[a-z]{2}(?:-[^/?#]+)?/browse/.+)'
		example:     'https://booth.pm/ja/browse/CATEGORY'
		new:         extractor.unported
	},
]
