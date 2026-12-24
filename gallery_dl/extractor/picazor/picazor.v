// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://picazor.com/
module picazor

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'PicazorUserExtractor'
		category:      'picazor'
		subcategory:   'user'
		directory_fmt: ['{category}', '{user}']
		filename_fmt:  '{id}_{num:>03}.{extension}'
		archive_fmt:   '{id}_{num}'
		root:          'https://picazor.com'
		browser:       'firefox'
		pattern:       r'(?:https?://)?(?:www\.)?picazor\.com/[a-z]{2}/([^/?#]+)'
		example:       'https://picazor.com/en/USERNAME'
		new:           extractor.unported
	},
]
