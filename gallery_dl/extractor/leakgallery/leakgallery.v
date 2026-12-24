// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://leakgallery.com
module leakgallery

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?leakgallery\.com'

// site is what the classes have in common.
const site = Class{
	category:      'leakgallery'
	directory_fmt: ['{category}', '{creator}']
	filename_fmt:  '{id}_{filename}.{extension}'
	archive_fmt:   '{creator}_{id}'
}

pub const classes = [
	Class{
		...site
		name:        'LeakgalleryUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + '/(?!trending-medias|most-liked|random/medias)([^/?#]+)(?:/(Photos|Videos|All))?(?:/(MostRecent|MostViewed|MostLiked))?/?\$'
		example:     'https://leakgallery.com/creator'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'LeakgalleryTrendingExtractor'
		subcategory: 'trending'
		pattern:     base_pattern + r'/trending-medias(?:/([\w-]+))?'
		example:     'https://leakgallery.com/trending-medias/Week'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'LeakgalleryMostlikedExtractor'
		subcategory: 'mostliked'
		pattern:     base_pattern + '/most-liked'
		example:     'https://leakgallery.com/most-liked'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'LeakgalleryPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/([^/?#]+)/(\d+)'
		example:     'https://leakgallery.com/CREATOR/12345'
		new:         extractor.unported
	},
]
