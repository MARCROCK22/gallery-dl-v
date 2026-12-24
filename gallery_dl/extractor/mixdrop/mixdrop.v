// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://mixdrop.ag/
module mixdrop

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:         'MixdropFileExtractor'
		category:     'mixdrop'
		subcategory:  'file'
		filename_fmt: '{title} ({id}).{extension}'
		archive_fmt:  '{id}'
		root:         'https://mixdrop.ag'
		pattern:      r'(?:https?://)?(?:www\.)?m[1i]xdrop\.(?:com|net|top|ag|bz)/[fe]/([^/?#]+)'
		example:      'https://mixdrop.ag/f/0123456789abcdef'
		new:          extractor.unported
	},
]
