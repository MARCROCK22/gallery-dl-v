// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Generic information extractor
module generic

import gallery_dl.extractor { Class }

pub const classes = [
	Class{
		name:          'GenericExtractor'
		category:      'generic'
		directory_fmt: ['{category}', '{subcategory}', '{path}']
		archive_fmt:   '{imageurl}'
		pattern:       r'(?i)(?P<generic>g(?:eneric)?:)(?P<scheme>https?://)?(?P<domain>[-\w\.]+)(?P<path>/[^?#]*)?(?:\?(?P<query>[^#]*))?(?:\#(?P<fragment>.*))?'
		example:       'generic:https://www.nongnu.org/lzip/'
		new:           extractor.unported
	},
]
