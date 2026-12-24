// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://thefap.net/
module thefap

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?thefap\.net'

// site is what the classes have in common.
const site = Class{
	category:      'thefap'
	directory_fmt: ['{category}', '{model_name} ({model_id})']
	filename_fmt:  '{model}_{num:>03}.{extension}'
	archive_fmt:   '{model_id}_{filename}'
	root:          'https://thefap.net'
}

pub const classes = [
	Class{
		...site
		name:        'ThefapPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'(/([^/?#]+)-(\d+)/([^/?#]+)/i(\d+))'
		example:     'https://thefap.net/MODEL-12345/KIND/i12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'ThefapModelExtractor'
		subcategory: 'model'
		pattern:     base_pattern + r'/([^/?#]+)-(\d+)'
		example:     'https://thefap.net/MODEL-12345/'
		new:         extractor.unported
	},
]
