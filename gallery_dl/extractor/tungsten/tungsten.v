// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tungsten.run/
module tungsten

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?tungsten\.run'

// site is what the classes have in common.
const site = Class{
	category:      'tungsten'
	directory_fmt: ['{category}', '{user[username]}']
	filename_fmt:  '{date} {title:?/ /}{uuid}.{extension}'
	archive_fmt:   '{uuid}'
	root:          'https://tungsten.run'
}

pub const classes = [
	Class{
		...site
		name:        'TungstenPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/post/(\w+)'
		example:     'https://tungsten.run/post/AbCdEfGhIjKlMnOp'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TungstenModelExtractor'
		subcategory: 'model'
		pattern:     base_pattern + r'/model/(\w+)(?:/?\?model_version=(\w+))?'
		example:     'https://tungsten.run/model/AbCdEfGhIjKlM'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TungstenUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/user/([^/?#]+)(?:/posts)?/?(?:\?([^#]+))?'
		example:     'https://tungsten.run/user/USER'
		new:         extractor.unported
	},
]
