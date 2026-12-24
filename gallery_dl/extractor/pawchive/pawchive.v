// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://pawchive.pw/
module pawchive

import gallery_dl.extractor { Class }
import gallery_dl.util

const base_pattern = r'(?:https?://)?(?:www\.)?pawchive\.(?:pw|st)'

// site is what the classes have in common.
const site = Class{
	category:         'pawchive'
	directory_fmt:    ['{category}', '{service}', '{user}']
	filename_fmt:     '{id}_{title[:180]}_{num:>02}_{filename[:180]}.{extension}'
	archive_fmt:      '{service}_{user}_{id}_{num}'
	root:             'https://pawchive.pw'
	cookies_domain:   '.pawchive.pw'
	useragent:        util.useragent_gallerydl
	request_interval: '1.0'
}

pub const classes = [
	Class{
		...site
		name:        'PawchiveUserExtractor'
		subcategory: 'user'
		pattern:     base_pattern + r'/([^/?#]+)/user/([^/?#]+)/?(?:\?([^#]+))?(?:$|\?|#)'
		example:     'https://pawchive.pw/SERVICE/user/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PawchivePostExtractor'
		subcategory: 'post'
		pattern:     base_pattern + r'/([^/?#]+)/user/([^/?#]+)/post/([^/?#]+)(/revisions?(?:/(\d*))?)?'
		example:     'https://pawchive.pw/SERVICE/user/12345/post/12345'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PawchivePostsExtractor'
		subcategory: 'posts'
		pattern:     base_pattern + r'/posts(?:/?\?([^#]+))?'
		example:     'https://pawchive.pw/posts'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PawchiveFavoriteExtractor'
		subcategory: 'favorite'
		pattern:     base_pattern + r'/(?:account/)?favorites(?:/?\?([^#]+))?'
		example:     'https://pawchive.pw/favorites'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'PawchiveArtistsExtractor'
		subcategory: 'artists'
		pattern:     base_pattern + r'/artists(?:\?([^#]+))?'
		example:     'https://pawchive.pw/artists'
		new:         extractor.unported
	},
]
