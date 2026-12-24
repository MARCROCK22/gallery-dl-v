// Copyright 2019-2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://www.pornhub.com/
module pornhub

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:[\w-]+\.)?pornhub\.com'

// site is what the classes have in common.
const site = Class{
	category: 'pornhub'
	root:     'https://www.pornhub.com'
}

pub const classes = [
	Class{
		...site
		name:          'PornhubGalleryExtractor'
		subcategory:   'gallery'
		directory_fmt: ['{category}', '{user}', '{gallery[id]} {gallery[title]}']
		filename_fmt:  '{num:>03}_{id}.{extension}'
		archive_fmt:   '{id}'
		pattern:       base_pattern + r'/album/(\d+)'
		example:       'https://www.pornhub.com/album/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'PornhubGifExtractor'
		subcategory:   'gif'
		directory_fmt: ['{category}', '{user}', 'gifs']
		filename_fmt:  '{id} {title}.{extension}'
		archive_fmt:   '{id}'
		pattern:       base_pattern + r'/gif/(\d+)'
		example:       'https://www.pornhub.com/gif/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'PornhubUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + '/((?:users|model|pornstar)/[^/?#]+)/?\$'
		example:     'https://www.pornhub.com/model/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PornhubPhotosExtractor'
		subcategory: 'photos'
		pattern:     base_pattern + '/((?:users|model|pornstar)/[^/?#]+)/(photos(?:/[^/?#]+)?)'
		example:     'https://www.pornhub.com/model/USER/photos'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PornhubGifsExtractor'
		subcategory: 'gifs'
		pattern:     base_pattern + '/((?:users|model|pornstar)/[^/?#]+)/(gifs(?:/[^/?#]+)?)'
		example:     'https://www.pornhub.com/model/USER/gifs'
		new:         extractor.unported
	},
]
