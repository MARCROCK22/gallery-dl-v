// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.dcinside.com/
module dcinside

import gallery_dl.extractor { Class }

// site is what the classes have in common.
const site = Class{
	category: 'dcinside'
}

pub const classes = [
	Class{
		...site
		name:          'DcinsideGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{username}']
		filename_fmt:  '{id} {title} {num:>02}.{extension}'
		archive_fmt:   '{id}_{num}'
		root:          'https://gall.dcinside.com'
		pattern:       r'(?:https?://)?gall\.dcinside\.com(/(?:mgallery/)?board/view/?\?([^#]+))'
		example:       'https://gall.dcinside.com/board/view/?id=ID&no=12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'DcinsideUserExtractor'
		subcategory: 'user'
		root:        'https://gallog.dcinside.com'
		pattern:     r'(?:https?://)?gallog\.dcinside\.com/([^/?#]+)(?:(/posting(?:/index)?)/?\?([^#]+))?'
		example:     'https://gallog.dcinside.com/USER'
		new:         extractor.unported
	},
]
