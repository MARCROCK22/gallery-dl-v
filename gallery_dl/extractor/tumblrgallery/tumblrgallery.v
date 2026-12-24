// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://tumblrgallery.xyz/
module tumblrgallery

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?tumblrgallery\.xyz'

// site is what the classes have in common.
const site = Class{
	category:      'tumblrgallery'
	directory_fmt: ['{category}', '{gallery_id} {title}']
	filename_fmt:  '{category}_{gallery_id}_{num:>03}_{id}.{extension}'
	archive_fmt:   '{gallery_id}_{num}'
	root:          'https://tumblrgallery.xyz'
	referer:       false
}

pub const classes = [
	Class{
		...site
		name:        'TumblrgalleryTumblrblogExtractor'
		subcategory: 'tumblrblog'
		pattern:     base_pattern + r'(/tumblrblog/gallery/(\d+)\.html)'
		example:     'https://tumblrgallery.xyz/tumblrblog/gallery/12345.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'TumblrgalleryPostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'(/post/(\d+)\.html)'
		example:     'https://tumblrgallery.xyz/post/12345.html'
		new:         extractor.unported
	},
	Class{
		...site
		name:          'TumblrgallerySearchExtractor'
		subcategory:   'search'
		directory_fmt: ['{category}', '{search_term}']
		filename_fmt:  '{category}_{num:>03}_{gallery_id}_{id}_{title}.{extension}'
		pattern:       base_pattern + r'(/s\.php\?q=([^&#]+))'
		example:       'https://tumblrgallery.xyz/s.php?q=QUERY'
		new:           extractor.unported
	},
]
