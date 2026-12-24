// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fapello.com/
module fapello

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?fapello\.(?:com|su)'

// site is what the classes have in common.
const site = Class{
	category: 'fapello'
}

pub const classes = [
	Class{
		...site
		name:          'FapelloPostExtractor'
		subcategory:   'post'
		directory_fmt: ['{category}', '{model}']
		filename_fmt:  '{model}_{id}.{extension}'
		archive_fmt:   '{type}_{model}_{id}'
		pattern:       base_pattern + r'/(?!search/|popular_videos/)([^/?#]+)/(\d+)'
		example:       'https://fapello.com/MODEL/12345/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'FapelloModelExtractor'
		subcategory: 'model'
		pattern:     base_pattern + '/(?!top-(?:likes|followers)|popular_videos|videos|trending|search/?\$)([^/?#]+)/?\$'
		example:     'https://fapello.com/model/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FapelloPathExtractor'
		subcategory: 'path'
		pattern:     base_pattern + '/(?!search/?\$)(top-(?:likes|followers)|videos|trending|popular_videos/[^/?#]+)/?\$'
		example:     'https://fapello.com/trending/'
		new:         extractor.unported
	},
]
