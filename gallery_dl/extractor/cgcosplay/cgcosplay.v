// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://cgcosplay.org/
module cgcosplay

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:             'CgcosplayPostExtractor'
		category:         'cgcosplay'
		subcategory:      'post'
		directory_fmt:    ['{category}', '{post_id} {title}']
		filename_fmt:     '{num:>03} {filename[:180]}.{extension}'
		archive_fmt:      '{post_id}_{num}'
		root:             'https://cgcosplay.org'
		request_interval: '0.5-1.5'
		pattern:          r'(?:https?://)?(?:www\.)?cgcosplay\.org/(\d+)'
		example:          'https://cgcosplay.org/12345/'
		new:              extractor.unported
	},
]
