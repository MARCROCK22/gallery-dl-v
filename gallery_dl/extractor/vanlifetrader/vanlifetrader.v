// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://vanlifetrader.com/
module vanlifetrader

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?vanlifetrader\.com'

// site is what the classes have in common.
const site = Class{
	category: 'vanlifetrader'
	root:     'https://vanlifetrader.com'
}

pub const classes = [
	Class{
		...site
		name:          'VanlifetraderListingExtractor'
		subcategory:   'listing'
		directory_fmt: ['{category}', '{title}']
		filename_fmt:  '{listing_id}_{num:>02}.{extension}'
		archive_fmt:   '{listing_id}_{num}'
		pattern:       base_pattern + '/listing/([^/?#]+)'
		example:       'https://vanlifetrader.com/listing/YEAR-MAKE-MODEL-HASH/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'VanlifetraderExploreExtractor'
		subcategory: 'explore'
		pattern:     base_pattern + '/explore'
		example:     'https://vanlifetrader.com/explore/'
		new:         extractor.unported
	},
]
