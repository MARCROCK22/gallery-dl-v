// Copyright 2026 Mike Fährmann
//
// This program is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License version 2 as
// published by the Free Software Foundation.

// Extractors for https://myfigurecollection.net/
module myfigurecollection

import gallery_dl.extractor { Class }

const base_pattern = r'(?:https?://)?(?:www\.)?myfigurecollection\.net'

// site is what the classes have in common.
const site = Class{
	category: 'myfigurecollection'
	parent:   true
	root:     'https://myfigurecollection.net'
}

pub const classes = [
	Class{
		...site
		name:          'MyfigurecollectionItemExtractor'
		subcategory:   'item'
		directory_fmt: ['{category}', 'Items']
		filename_fmt:  '{id}_{num:>02}_{filename}.{extension}'
		archive_fmt:   'i{id}_{num}'
		pattern:       base_pattern + r'/item/(\d+)'
		example:       'https://myfigurecollection.net/item/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'MyfigurecollectionPictureExtractor'
		subcategory:   'picture'
		directory_fmt: ['{category}', '{user}', 'Photos']
		filename_fmt:  '{id} {title}.{extension}'
		archive_fmt:   'p{id}'
		pattern:       base_pattern + r'/picture/(\d+)'
		example:       'https://myfigurecollection.net/picture/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:          'MyfigurecollectionArticleExtractor'
		subcategory:   'article'
		directory_fmt: ['{category}', '{user}', 'Articles', '{date:%Y-%m-%d} {id} {title}']
		filename_fmt:  '{num:>02}.{extension}'
		archive_fmt:   'a{id}_{num}'
		pattern:       base_pattern + r'/blogpost/(\d+)'
		example:       'https://myfigurecollection.net/blogpost/12345'
		new:           extractor.unported
	},
	Class{
		...site
		name:        'MyfigurecollectionUserExtractor'
		subcategory: 'user'
		no_cookies:  true
		dispatch:    true
		pattern:     base_pattern + r'/profile/([^/?#]+)/?(?:$|\?|#)'
		example:     'https://myfigurecollection.net/profile/USER'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MyfigurecollectionUserCollectionExtractor'
		subcategory: 'user-collection'
		pattern:     base_pattern + r'/(?:profile/([^/?#]+)/collection|\?(mode=view&username=[^&#]+&tab=collection[^#]*))'
		example:     'https://myfigurecollection.net/profile/USER/collection/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MyfigurecollectionUserPicturesExtractor'
		subcategory: 'user-pictures'
		pattern:     base_pattern + r'/(?:profile/([^/?#]+)/pictures|\?(mode=view&username=[^&#]+&tab=pictures[^#]*))'
		example:     'https://myfigurecollection.net/profile/USER/pictures/'
		new:         extractor.unported
	},
	Class{
		...site
		name:        'MyfigurecollectionUserArticlesExtractor'
		subcategory: 'user-articles'
		pattern:     base_pattern + r'/(?:profile/([^/?#]+)/blogposts|\?(mode=view&username=[^&#]+&tab=blogposts[^#]*))'
		example:     'https://myfigurecollection.net/profile/USER/blogposts/'
		new:         extractor.unported
	},
]
