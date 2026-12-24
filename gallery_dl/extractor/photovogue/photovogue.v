// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.vogue.com/photovogue/
module photovogue

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'PhotovogueUserExtractor'
		category:      'photovogue'
		subcategory:   'user'
		directory_fmt: ['{category}', '{photographer[id]} {photographer[name]}']
		filename_fmt:  '{id} {title}.{extension}'
		archive_fmt:   '{id}'
		pattern:       r'(?:https?://)?(?:www\.)?vogue\.com/photovogue/photographers/(\d+)'
		example:       'https://www.vogue.com/photovogue/photographers/12345'
		new:           extractor.unported
	},
]
