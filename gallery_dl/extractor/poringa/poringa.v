// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for http://www.poringa.net/
module poringa

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?poringa\.net'

// site is what the classes have in common.
const site = Class{
	category:      'poringa'
	directory_fmt: ['{category}', '{user}', '{post_id}']
	filename_fmt:  '{post_id}_{title}_{num:>03}_{filename}.{extension}'
	archive_fmt:   '{post_id}_{num}'
	root:          'http://www.poringa.net'
}

pub const classes = [
	Class{
		...site
		name:        'PoringaPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/posts/imagenes/(\d+)'
		example:     'http://www.poringa.net/posts/imagenes/12345/TITLE.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PoringaUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/(\w+)$'
		example:     'http://www.poringa.net/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PoringaSearchExtractor'
		subcategory: 'search'
		pattern:     base_pattern + r'/buscar/\?&?q=([^&#]+)'
		example:     'http://www.poringa.net/buscar/?q=QUERY'
		new:         extractor.unported
	},
]
