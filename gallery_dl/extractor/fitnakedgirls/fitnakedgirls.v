// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://fitnakedgirls.com/
module fitnakedgirls

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?fitnakedgirls\.com'

// site is what the classes have in common.
const site = Class{
	category:      'fitnakedgirls'
	directory_fmt: ['{category}', '{title}']
	root:          'https://fitnakedgirls.com'
}

pub const classes = [
	Class{
		...site
		name:        'FitnakedgirlsGalleryExtractor'
		subcategory: 'gallery'
		archive_fmt: '{gallery_id}_{filename}'
		pattern:     base_pattern + r'/photos/gallery/([\w-]+)/?$'
		example:     'https://fitnakedgirls.com/photos/gallery/MODEL-nude/'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'FitnakedgirlsCategoryExtractor'
		subcategory:   'category'
		directory_fmt: ['{category}']
		pattern:       base_pattern + r'/photos/gallery/category/([\w-]+)'
		example:       'https://fitnakedgirls.com/photos/gallery/category/CATEGORY/'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'FitnakedgirlsTagExtractor'
		subcategory:   'tag'
		directory_fmt: ['{category}']
		pattern:       base_pattern + r'/photos/gallery/tag/([\w-]+)'
		example:       'https://fitnakedgirls.com/photos/gallery/tag/TAG/'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'FitnakedgirlsVideoExtractor'
		subcategory: 'video'
		archive_fmt: '{video_id}_{filename}'
		pattern:     base_pattern + r'/videos/(\d+)/(\d+)/([\w-]+)'
		example:     'https://fitnakedgirls.com/videos/2025/08/VIDEO-TITLE/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'FitnakedgirlsBlogExtractor'
		subcategory: 'blog'
		archive_fmt: '{post_id}_{filename}'
		pattern:     base_pattern + r'/fitblog/([\w-]+)'
		example:     'https://fitnakedgirls.com/fitblog/MODEL-NAME/'
		new:         extractor.unported
	},
]
