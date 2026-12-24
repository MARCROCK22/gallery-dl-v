// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://desktopography.net/
module desktopography

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?desktopography\.net'

// site is what the classes have in common.
const site = Class{
	category:    'desktopography'
	archive_fmt: '{filename}'
	root:        'https://desktopography.net'
}

pub const classes = [
	Class{
		...site
		name:        'DesktopographySiteExtractor'
		subcategory: 'site'
		pattern:     base_pattern + '/\$'
		example:     'https://desktopography.net/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'DesktopographyExhibitionExtractor'
		subcategory: 'exhibition'
		pattern:     base_pattern + '/exhibition-([^/?#]+)/'
		example:     'https://desktopography.net/exhibition-2020/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'DesktopographyEntryExtractor'
		subcategory: 'entry'
		pattern:     base_pattern + r'/portfolios/([\w-]+)'
		example:     'https://desktopography.net/portfolios/NAME/'
		new:         extractor.unported
	},
]
