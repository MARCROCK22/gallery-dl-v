// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://whitekitten.art/
module whitekitten

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?whitekitten\.art'

// site is what the classes have in common.
const site = Class{
	category:     'whitekitten'
	basecategory: 'booru'
	filename_fmt: '{category}_{id}_{file[fileOrder]}.{extension}'
	archive_fmt:  '{id}_{file[id]}'
	root:         'https://whitekitten.art'
}

pub const classes = [
	Class{
		...site
		name:          'WhitekittenTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}', '{search_tags}']
		pattern:       base_pattern + r'/?(?:\?([^#]*))?$'
		example:       'https://whitekitten.art/?q=TAG'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'WhitekittenPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/posts/(\d+)'
		example:     'https://whitekitten.art/posts/12345'
		new:         extractor.unported
	},
]
